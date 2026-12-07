/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

// Model tests against a fake KlashCoreTransport: the models must update
// incrementally (no resets for unchanged structure) and stay consistent
// under QAbstractItemModelTester. The core lifecycle is covered too: a
// stop issued while a start is still in flight must take the started
// core down, and must not outlive a failed start. So is the VPN state
// machine, against a fake platform backend: every transition must end in
// a state that matches the core and the interface.

#include <QAbstractItemModelTester>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSemaphore>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QtTest>

#include <fcntl.h>
#include <unistd.h>

#include "ConnectionsModel.h"
#include "KlashCore.h"
#include "KlashCoreClient.h"
#include "LogModel.h"
#include "ProxiesModel.h"
#include "ProxyGroupModel.h"
#include "VpnController.h"

namespace
{

// Answers each method with a canned result and records the requests
class FakeTransport : public KlashCoreTransport
{
public:
    QHash<QString, QJsonValue> results;
    QStringList calls;

    QByteArray call(const QByteArray &request) override
    {
        const QJsonObject req = QJsonDocument::fromJson(request).object();
        const QString method = req.value(QStringLiteral("method")).toString();
        calls.append(method);
        QJsonObject response{{QStringLiteral("ok"), true}};
        if (results.contains(method)) {
            response.insert(QStringLiteral("result"), results.value(method));
        }
        return QJsonDocument(response).toJson(QJsonDocument::Compact);
    }
};

// Parks core.start on a semaphore so a test can issue calls while the
// start is still in flight
class GatedTransport : public KlashCoreTransport
{
public:
    QSemaphore gate;
    bool failStart = false;
    bool failStop = false;
    QStringList calls;

    QByteArray call(const QByteArray &request) override
    {
        const QJsonObject req = QJsonDocument::fromJson(request).object();
        const QString method = req.value(QStringLiteral("method")).toString();
        if (method == QLatin1String("core.start")) {
            gate.acquire();
            if (failStart) {
                return R"({"ok":false,"error":"start failed"})";
            }
        }
        if (method == QLatin1String("core.stop") && failStop) {
            calls.append(method);
            return R"({"ok":false,"error":"stop failed"})";
        }
        calls.append(method);
        return QJsonDocument(QJsonObject{{QStringLiteral("ok"), true}})
            .toJson(QJsonDocument::Compact);
    }
};

// The platform half of the VPN, counting what the controller asks of it
class FakeVpnBackend : public VpnBackend
{
public:
    using VpnBackend::VpnBackend;
    int starts = 0;
    int stops = 0;
    void start() override { ++starts; }
    void stop() override { ++stops; }
};

// A descriptor the test can check for closed afterwards; the other end
// is closed right away
int openTunStandIn()
{
    int fds[2];
    if (pipe(fds) != 0) {
        return -1;
    }
    close(fds[1]);
    return fds[0];
}

bool fdIsOpen(int fd)
{
    return fcntl(fd, F_GETFD) != -1;
}

QJsonObject proxy(const QString &name, int delay = 0, const QStringList &members = {}, const QString &now = {})
{
    QJsonObject o{{QStringLiteral("name"), name},
                  {QStringLiteral("type"), members.isEmpty() ? QStringLiteral("Socks5") : QStringLiteral("Selector")},
                  {QStringLiteral("isGroup"), !members.isEmpty()},
                  {QStringLiteral("delay"), delay}};
    if (!members.isEmpty()) {
        o.insert(QStringLiteral("members"), QJsonArray::fromStringList(members));
        o.insert(QStringLiteral("now"), now);
    }
    return o;
}

KlashConnection connection(const QString &id, qint64 start, qint64 download = 0)
{
    KlashConnection c;
    c.id = id;
    c.host = id + QStringLiteral(".example:443");
    c.start = start;
    c.download = download;
    return c;
}

QVector<KlashLogEntry> logs(quint64 from, int count, int level = 1)
{
    QVector<KlashLogEntry> out;
    for (int i = 0; i < count; ++i) {
        out.append(KlashLogEntry{from + i, level, 0, QStringLiteral("line %1").arg(from + i)});
    }
    return out;
}

} // namespace

class TestModels : public QObject
{
    Q_OBJECT

private:
    std::shared_ptr<FakeTransport> m_fake;
    QTemporaryDir m_dir;

    void setProxies(const QJsonArray &list)
    {
        m_fake->results.insert(QStringLiteral("proxies.list"), list);
        KlashCore::instance()->refreshProxies();
    }

private Q_SLOTS:
    void initTestCase()
    {
        m_fake = std::make_shared<FakeTransport>();
        KlashCoreClient::instance()->setTransport(m_fake);
        m_fake->results.insert(QStringLiteral("core.init"),
                               QJsonObject{{QStringLiteral("configPath"),
                                            m_dir.filePath(QStringLiteral("config.yaml"))}});
        KlashCore::instance()->initialize(m_dir.path());
        // Pretend a core runs so the snapshot is read
        KlashCore::instance()->attachRunningCore(false);
    }

    void proxyGroupUpdatesInPlace()
    {
        setProxies({proxy("A", 0), proxy("B", 0), proxy("G", 0, {"A", "B"}, "A")});

        ProxyGroupModel model;
        QAbstractItemModelTester tester(&model, QAbstractItemModelTester::FailureReportingMode::QtTest);
        model.setGroup(QStringLiteral("G"));
        QCOMPARE(model.count(), 2);
        QCOMPARE(model.now(), QStringLiteral("A"));

        QSignalSpy resets(&model, &QAbstractItemModel::modelReset);
        QSignalSpy changes(&model, &QAbstractItemModel::dataChanged);
        QSignalSpy nowChanges(&model, &ProxyGroupModel::nowChanged);

        // A delay result and a new selection: same rows, no reset
        setProxies({proxy("A", 0), proxy("B", 120), proxy("G", 0, {"A", "B"}, "B")});
        QCOMPARE(resets.count(), 0);
        QCOMPARE(changes.count(), 1); // only B's row
        QCOMPARE(model.data(model.index(1), ProxyGroupModel::DelayRole).toInt(), 120);
        QCOMPARE(nowChanges.count(), 1);
        QCOMPARE(model.now(), QStringLiteral("B"));

        // Membership change: a reset is the right signal
        setProxies({proxy("A", 0), proxy("B", 120), proxy("C", 0), proxy("G", 0, {"A", "B", "C"}, "B")});
        QCOMPARE(resets.count(), 1);
        QCOMPARE(model.count(), 3);
    }

    void groupsOnlyKeepsConfigOrder()
    {
        setProxies({proxy("A"), proxy("Z", 0, {"A"}, "A"), proxy("M", 0, {"A"}, "A")});
        ProxiesModel model;
        QAbstractItemModelTester tester(&model, QAbstractItemModelTester::FailureReportingMode::QtTest);
        model.setGroupsOnly(true);
        QCOMPARE(model.count(), 2);
        QCOMPARE(model.data(model.index(0), ProxiesModel::NameRole).toString(), QStringLiteral("Z"));
        QCOMPARE(model.data(model.index(1), ProxiesModel::NameRole).toString(), QStringLiteral("M"));
        QCOMPARE(model.data(model.index(0), ProxiesModel::GroupCountRole).toInt(), 1);
    }

    void proxiesNameLookups()
    {
        setProxies({proxy("A"), proxy("Z", 0, {"A"}, "A"), proxy("M", 0, {"A"}, "A")});
        ProxiesModel model;
        model.setGroupsOnly(true);
        QCOMPARE(model.nameAt(0), QStringLiteral("Z"));
        QCOMPARE(model.nameAt(1), QStringLiteral("M"));
        // A row that is not there yields no name
        QCOMPARE(model.nameAt(2), QString());
        QCOMPARE(model.nameAt(-1), QString());
        QVERIFY(model.hasName(QStringLiteral("M")));
        // Not a group, so the groups-only model does not list it
        QVERIFY(!model.hasName(QStringLiteral("A")));
        QVERIFY(!model.hasName(QStringLiteral("nope")));
    }

    void unchangedSnapshotEmitsNothing()
    {
        setProxies({proxy("A", 10)});
        QSignalSpy spy(KlashCore::instance(), &KlashCore::proxiesChanged);
        setProxies({proxy("A", 10)});
        QCOMPARE(spy.count(), 0);
    }

    void connectionsMergeWithoutReset()
    {
        ConnectionsModel model;
        QAbstractItemModelTester tester(&model, QAbstractItemModelTester::FailureReportingMode::QtTest);
        QSignalSpy resets(&model, &QAbstractItemModel::modelReset);

        // Newest first
        model.merge({connection("c3", 300), connection("c2", 200), connection("c1", 100)});
        QCOMPARE(model.count(), 3);

        QSignalSpy inserted(&model, &QAbstractItemModel::rowsInserted);
        QSignalSpy removed(&model, &QAbstractItemModel::rowsRemoved);
        QSignalSpy changed(&model, &QAbstractItemModel::dataChanged);

        // c4 arrives, c2 closes, c1 transfers data
        model.merge({connection("c4", 400), connection("c3", 300), connection("c1", 100, 4096)});
        QCOMPARE(resets.count(), 0);
        QCOMPARE(inserted.count(), 1);
        QCOMPARE(removed.count(), 1);
        QCOMPARE(changed.count(), 1);

        const QStringList expected{"c4", "c3", "c1"};
        for (int i = 0; i < expected.size(); ++i) {
            QCOMPARE(model.data(model.index(i), ConnectionsModel::IdRole).toString(), expected.at(i));
        }
        QCOMPARE(model.data(model.index(2), ConnectionsModel::DownloadRole).toLongLong(), 4096);

        // Everything closes
        model.merge({});
        QCOMPARE(model.count(), 0);
        QCOMPARE(resets.count(), 0);
    }

    void connectionsRemoveRuns()
    {
        ConnectionsModel model;
        QAbstractItemModelTester tester(&model, QAbstractItemModelTester::FailureReportingMode::QtTest);
        model.merge({connection("e", 5), connection("d", 4), connection("c", 3), connection("b", 2), connection("a", 1)});
        QSignalSpy removed(&model, &QAbstractItemModel::rowsRemoved);
        model.merge({connection("e", 5), connection("a", 1)});
        QCOMPARE(removed.count(), 1); // d, c, b removed as one run
        QCOMPARE(model.count(), 2);
    }

    void logTrimsWithoutReset()
    {
        LogModel *model = LogModel::instance();
        model->clear();
        QAbstractItemModelTester tester(model, QAbstractItemModelTester::FailureReportingMode::QtTest);
        QSignalSpy resets(model, &QAbstractItemModel::modelReset);
        QSignalSpy removed(model, &QAbstractItemModel::rowsRemoved);

        model->append(logs(1, LogModel::maxHistory));
        QCOMPARE(model->count(), LogModel::maxHistory);

        // Past the cap the oldest rows leave through rowsRemoved
        model->append(logs(LogModel::maxHistory + 1, 10));
        QCOMPARE(model->count(), LogModel::maxHistory);
        QCOMPARE(resets.count(), 0);
        QCOMPARE(removed.count(), 1);
        QCOMPARE(model->data(model->index(0), LogModel::MessageRole).toString(), QStringLiteral("line 11"));
    }

    void logFilterTrimsOnlyVisible()
    {
        LogModel *model = LogModel::instance();
        model->clear();
        model->setLevelFilter(3); // errors only
        QAbstractItemModelTester tester(model, QAbstractItemModelTester::FailureReportingMode::QtTest);

        model->append(logs(1, 5, 3));
        model->append(logs(6, LogModel::maxHistory - 5, 1)); // fills the cap with info
        QCOMPARE(model->count(), 5);
        model->append(logs(LogModel::maxHistory + 1, 2, 1)); // trims two error lines
        QCOMPARE(model->count(), 3);
        model->setLevelFilter(-1);
    }

    void clientReportsErrors()
    {
        class Failing : public KlashCoreTransport
        {
        public:
            QByteArray call(const QByteArray &) override
            {
                return R"({"ok":false,"error":"boom"})";
            }
        };
        KlashCoreClient::instance()->setTransport(std::make_shared<Failing>());
        QCOMPARE(KlashCoreClient::instance()->selectProxy("G", "A"), QStringLiteral("boom"));
        QCOMPARE(KlashCoreClient::instance()->verify("x"), QStringLiteral("boom"));
        KlashCoreClient::instance()->setTransport(m_fake);
    }

    void stopDuringStartStopsTheStartedCore()
    {
        auto gated = std::make_shared<GatedTransport>();
        KlashCoreClient::instance()->setTransport(gated);
        KlashCore *core = KlashCore::instance();
        core->detachCore(); // forget the core attachRunningCore() set up
        QVERIFY(!core->coreRunning());

        QSignalSpy stopped(core, &KlashCore::coreStopped);
        QSignalSpy failed(core, &KlashCore::coreStartFailed);

        core->startCore();
        QTRY_COMPARE(core->coreStarting(), true); // parked in the start

        // A stop now must not be swallowed: it takes the core down as
        // soon as the start reports back
        core->stopCore();
        gated->gate.release();
        QTRY_VERIFY(stopped.count() >= 1); // the whole start → stop chain ran

        QVERIFY(!core->coreRunning());
        QVERIFY(!core->coreStarting());
        QCOMPARE(failed.count(), 0);
        QVERIFY(gated->calls.indexOf(QStringLiteral("core.stop"))
                > gated->calls.indexOf(QStringLiteral("core.start")));

        KlashCoreClient::instance()->setTransport(m_fake);
    }

    void stopRequestDoesNotSurviveAFailedStart()
    {
        auto gated = std::make_shared<GatedTransport>();
        gated->failStart = true;
        KlashCoreClient::instance()->setTransport(gated);
        KlashCore *core = KlashCore::instance();
        core->detachCore();

        QSignalSpy failed(core, &KlashCore::coreStartFailed);
        QSignalSpy started(core, &KlashCore::coreStarted);

        core->startCore();
        QTRY_COMPARE(core->coreStarting(), true);
        core->stopCore(); // must be dropped when the start fails
        gated->gate.release();
        QTRY_COMPARE(failed.count(), 1);
        QVERIFY(!core->coreRunning());
        QVERIFY(!core->coreStarting());
        QCOMPARE(started.count(), 0);

        // The next start must not inherit the stale stop request
        auto fresh = std::make_shared<GatedTransport>();
        KlashCoreClient::instance()->setTransport(fresh);
        core->startCore();
        fresh->gate.release();
        QTRY_COMPARE(started.count(), 1); // our start reported back
        QVERIFY(core->coreRunning());
        // A leaked stop would have taken the freshly started core down
        QTest::qWait(50);
        QVERIFY(core->coreRunning());
        QCOMPARE(fresh->calls.count(QStringLiteral("core.stop")), 0);

        core->detachCore();
        KlashCoreClient::instance()->setTransport(m_fake);
    }

    // ---- VPN state machine ----

    // Brings the VPN up to Connected on a gated core; returns the backend
    FakeVpnBackend *connectVpn(const std::shared_ptr<GatedTransport> &gated)
    {
        KlashCoreClient::instance()->setTransport(gated);
        KlashCore::instance()->detachCore();
        auto *vpn = VpnController::instance();
        auto backend = std::make_unique<FakeVpnBackend>(vpn);
        FakeVpnBackend *raw = backend.get();
        vpn->setBackendForTesting(std::move(backend));
        vpn->start();
        if (vpn->state() != VpnController::Connecting || raw->starts != 1) {
            return nullptr;
        }
        vpn->onTunEstablished(openTunStandIn());
        return raw;
    }

    void finishVpnTest()
    {
        KlashCore::instance()->detachCore();
        VpnController::instance()->setBackendForTesting(nullptr);
        KlashCoreClient::instance()->setTransport(m_fake);
    }

    void vpnConnectsWhenTheCoreStartsOnTheTun()
    {
        auto gated = std::make_shared<GatedTransport>();
        FakeVpnBackend *backend = connectVpn(gated);
        QVERIFY(backend);
        auto *vpn = VpnController::instance();
        QTRY_VERIFY(KlashCore::instance()->coreStarting());
        gated->gate.release();
        QTRY_COMPARE(vpn->state(), VpnController::Connected);
        QCOMPARE(backend->stops, 0);

        vpn->stop();
        QTRY_COMPARE(vpn->state(), VpnController::Disconnected);
        QCOMPARE(backend->stops, 1); // the interface follows the core down
        finishVpnTest();
    }

    void vpnStopDuringCoreStartTakesEverythingDown()
    {
        auto gated = std::make_shared<GatedTransport>();
        FakeVpnBackend *backend = connectVpn(gated);
        QVERIFY(backend);
        auto *vpn = VpnController::instance();
        QTRY_VERIFY(KlashCore::instance()->coreStarting());

        vpn->stop();
        QCOMPARE(vpn->state(), VpnController::Disconnecting);
        gated->gate.release();
        QTRY_COMPARE(vpn->state(), VpnController::Disconnected);
        QVERIFY(!KlashCore::instance()->coreRunning());
        QCOMPARE(backend->stops, 1);
        finishVpnTest();
    }

    void vpnFailedStartDuringStopTakesTheTunDown()
    {
        auto gated = std::make_shared<GatedTransport>();
        gated->failStart = true;
        FakeVpnBackend *backend = connectVpn(gated);
        QVERIFY(backend);
        auto *vpn = VpnController::instance();
        QTRY_VERIFY(KlashCore::instance()->coreStarting());

        vpn->stop();
        gated->gate.release();
        QTRY_COMPARE(vpn->state(), VpnController::Disconnected);
        QCOMPARE(backend->stops, 1);
        finishVpnTest();
    }

    void vpnFailedStopStaysConnected()
    {
        auto gated = std::make_shared<GatedTransport>();
        FakeVpnBackend *backend = connectVpn(gated);
        QVERIFY(backend);
        auto *vpn = VpnController::instance();
        gated->gate.release();
        QTRY_COMPARE(vpn->state(), VpnController::Connected);

        QSignalSpy errors(vpn, &VpnController::error);
        gated->failStop = true;
        vpn->stop();
        QTRY_COMPARE(errors.count(), 1);
        // The core and the tunnel are still up: say so
        QCOMPARE(vpn->state(), VpnController::Connected);
        QCOMPARE(backend->stops, 0);
        gated->failStop = false;
        finishVpnTest();
    }

    void vpnRevokeEndsDisconnectedWithoutReachingTheService()
    {
        auto gated = std::make_shared<GatedTransport>();
        FakeVpnBackend *backend = connectVpn(gated);
        QVERIFY(backend);
        auto *vpn = VpnController::instance();
        gated->gate.release();
        QTRY_COMPARE(vpn->state(), VpnController::Connected);

        vpn->onVpnStopped(QStringLiteral("revoked"));
        QTRY_COMPARE(vpn->state(), VpnController::Disconnected);
        QVERIFY(!KlashCore::instance()->coreRunning());
        QCOMPARE(backend->stops, 0); // the service tore itself down
        finishVpnTest();
    }

    void vpnRevokeWithFailedStopEndsDisconnected()
    {
        auto gated = std::make_shared<GatedTransport>();
        FakeVpnBackend *backend = connectVpn(gated);
        QVERIFY(backend);
        auto *vpn = VpnController::instance();
        gated->gate.release();
        QTRY_COMPARE(vpn->state(), VpnController::Connected);

        QSignalSpy errors(vpn, &VpnController::error);
        gated->failStop = true;
        vpn->onVpnStopped(QStringLiteral("revoked"));
        QTRY_VERIFY(errors.count() >= 2); // the revoke, then the failed stop
        // The tunnel is gone whatever the core said
        QCOMPARE(vpn->state(), VpnController::Disconnected);
        QCOMPARE(backend->stops, 0);
        gated->failStop = false;
        finishVpnTest();
    }

    void vpnRevokeDuringCoreStartStopsTheStartedCore()
    {
        auto gated = std::make_shared<GatedTransport>();
        FakeVpnBackend *backend = connectVpn(gated);
        QVERIFY(backend);
        auto *vpn = VpnController::instance();
        QTRY_VERIFY(KlashCore::instance()->coreStarting());

        vpn->onVpnStopped(QStringLiteral("revoked"));
        QTRY_COMPARE(vpn->state(), VpnController::Disconnecting);
        gated->gate.release();
        QTRY_COMPARE(vpn->state(), VpnController::Disconnected);
        // A core left running on the dead interface would blackhole traffic
        QTRY_VERIFY(!KlashCore::instance()->coreRunning());
        QVERIFY(gated->calls.contains(QStringLiteral("core.stop")));
        QCOMPARE(backend->stops, 0);
        finishVpnTest();
    }

    void vpnTunArrivingAfterCancelIsClosed()
    {
        auto *vpn = VpnController::instance();
        auto backend = std::make_unique<FakeVpnBackend>(vpn);
        FakeVpnBackend *raw = backend.get();
        vpn->setBackendForTesting(std::move(backend));
        QCOMPARE(vpn->state(), VpnController::Disconnected);

        // The user cancelled while the system was still building the
        // interface: nobody will ever read this descriptor
        const int fd = openTunStandIn();
        QVERIFY(fdIsOpen(fd));
        vpn->onTunEstablished(fd);
        QTRY_VERIFY(!fdIsOpen(fd));
        QCOMPARE(raw->stops, 1);
        QVERIFY(!KlashCore::instance()->coreStarting());
        finishVpnTest();
    }
};

QTEST_GUILESS_MAIN(TestModels)
#include "test_models.moc"
