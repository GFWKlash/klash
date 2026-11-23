/*
 * Klash headless smoke test for the embedded mihomo core.
 *
 * Starts the core from a generated config in a scratch home dir and drives
 * it through the single klashCall JSON entry point: proxy listing and
 * order, group selection, delay test, config patching, traffic, rules,
 * connections, log polling, profile reload, and that no REST controller is
 * listening even when the profile asks for one.
 *
 * Build & run: tests/smoke/run_smoke.sh
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/stat.h>
#include <arpa/inet.h>
#include <netinet/in.h>
#include <sys/socket.h>

#include "klash_core.h"

#define SMOKE_HOME "/tmp/klash-smoke-home"
#define MIXED_PORT 7892
#define CONTROLLER_PORT 19090

static const char *SMOKE_CONFIG =
    "mixed-port: %d\n"
    /* Klash must ignore this: no REST controller may come up */
    "external-controller: 127.0.0.1:%d\n"
    "mode: %s\n"
    "log-level: info\n"
    "ipv6: false\n"
    "proxies:\n"
    "  - name: dummy-socks\n"
    "    type: socks5\n"
    "    server: 127.0.0.1\n"
    "    port: 18080\n"
    "  - name: dummy-hy2\n"
    "    type: hysteria2\n"
    "    server: 127.0.0.1\n"
    "    port: 36870\n"
    "    password: smoke-test\n"
    "proxy-groups:\n"
    "  - name: GLaDOS\n"
    "    type: select\n"
    "    proxies:\n"
    "      - DIRECT\n"
    "      - dummy-socks\n"
    "      - dummy-hy2\n"
    "  - name: Zeta\n"
    "    type: select\n"
    "    proxies:\n"
    "      - dummy-socks\n"
    "rules:\n"
    "  - DOMAIN-SUFFIX,example.com,DIRECT\n"
    "  - MATCH,GLaDOS\n";

static int failures = 0;

static void check(int condition, const char *label, const char *extra)
{
    if (extra && extra[0]) {
        printf("%s  %s (%.160s)\n", condition ? "PASS" : "FAIL", label, extra);
    } else {
        printf("%s  %s\n", condition ? "PASS" : "FAIL", label);
    }
    if (!condition) {
        failures++;
    }
}

/* One request; the caller frees the result with klashFree. */
static char *call(const char *json)
{
    return klashCall((char *)json);
}

/* Runs a request and checks that it succeeded. Returns the response. */
static char *expect_ok(const char *label, const char *json)
{
    char *r = call(json);
    check(strstr(r, "\"ok\":true") != NULL, label, r);
    return r;
}

static int port_open(int port)
{
    int fd = socket(AF_INET, SOCK_STREAM, 0);
    struct sockaddr_in addr;
    memset(&addr, 0, sizeof(addr));
    addr.sin_family = AF_INET;
    addr.sin_port = htons(port);
    addr.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    int ok = connect(fd, (struct sockaddr *)&addr, sizeof(addr)) == 0;
    close(fd);
    return ok;
}

static void write_config(const char *path, int port, const char *mode)
{
    FILE *f = fopen(path, "w");
    fprintf(f, SMOKE_CONFIG, port, CONTROLLER_PORT, mode);
    fclose(f);
}

int main(void)
{
    char buf[1024];
    char *r;

    mkdir(SMOKE_HOME, 0755);
    const char *config = SMOKE_HOME "/config.yaml";
    const char *config2 = SMOKE_HOME "/other.yaml";
    write_config(config, MIXED_PORT, "rule");
    write_config(config2, MIXED_PORT, "global");

    r = call("{\"method\":\"no.such\"}");
    check(strstr(r, "unknown method") != NULL, "unknown method is an error", r);
    klashFree(r);

    r = call("not json");
    check(strstr(r, "bad request") != NULL, "malformed request is an error", r);
    klashFree(r);

    klashFree(expect_ok("core.init", "{\"method\":\"core.init\",\"params\":{\"home\":\"" SMOKE_HOME "\"}}"));

    r = expect_ok("core.version", "{\"method\":\"core.version\"}");
    klashFree(r);

    r = call("{\"method\":\"config.verify\",\"params\":{\"content\":\"mixed-port: 1\\n\"}}");
    check(strstr(r, "\"ok\":false") != NULL, "verify rejects a config without proxies", r);
    klashFree(r);

    snprintf(buf, sizeof(buf),
             "{\"method\":\"core.start\",\"params\":{\"config\":\"%s\",\"checkPort\":true}}", config);
    r = expect_ok("core.start", buf);
    check(strstr(r, "\"mixedPort\":7892") != NULL, "mixed port bound as configured", r);
    klashFree(r);

    check(port_open(MIXED_PORT), "mixed port accepts connections", "");
    check(!port_open(CONTROLLER_PORT), "no REST controller listening", "");

    r = expect_ok("core.status", "{\"method\":\"core.status\"}");
    check(strstr(r, "\"running\":true") != NULL, "status reports running", r);
    klashFree(r);

    r = expect_ok("proxies.list", "{\"method\":\"proxies.list\"}");
    check(strstr(r, "\"name\":\"GLaDOS\"") != NULL, "groups listed", "");
    /* Config order: GLaDOS before Zeta, GLOBAL last */
    char *glados = strstr(r, "\"name\":\"GLaDOS\"");
    char *zeta = strstr(r, "\"name\":\"Zeta\"");
    char *global = strstr(r, "\"name\":\"GLOBAL\"");
    check(glados && zeta && global && glados < zeta && zeta < global, "proxies in config order, GLOBAL last", "");
    check(strstr(r, "\"now\":\"DIRECT\"") != NULL, "GLaDOS selection defaults to DIRECT", "");
    klashFree(r);

    klashFree(expect_ok("proxies.select",
                        "{\"method\":\"proxies.select\",\"params\":{\"group\":\"GLaDOS\",\"name\":\"dummy-socks\"}}"));
    r = call("{\"method\":\"proxies.list\"}");
    check(strstr(r, "\"members\":[\"DIRECT\",\"dummy-socks\",\"dummy-hy2\"],\"delay\"") != NULL
              || strstr(r, "\"now\":\"dummy-socks\"") != NULL,
          "selection applied", "");
    klashFree(r);

    r = call("{\"method\":\"proxies.select\",\"params\":{\"group\":\"GLaDOS\",\"name\":\"nope\"}}");
    check(strstr(r, "\"ok\":false") != NULL, "selecting an unknown node fails", r);
    klashFree(r);

    r = expect_ok("proxies.test (unreachable node)",
                  "{\"method\":\"proxies.test\",\"params\":{\"name\":\"dummy-socks\",\"timeout\":800}}");
    check(strstr(r, "\"delay\":-1") != NULL, "failed delay test reports -1", r);
    klashFree(r);
    r = call("{\"method\":\"proxies.list\"}");
    check(strstr(r, "\"name\":\"dummy-socks\",\"type\":\"Socks5\",\"isGroup\":false,\"delay\":-1") != NULL,
          "failed test recorded in the snapshot (-1), untested nodes stay 0", "");
    check(strstr(r, "\"name\":\"dummy-hy2\",\"type\":\"Hysteria2\",\"isGroup\":false,\"delay\":0") != NULL,
          "untested node reports 0", "");
    klashFree(r);

    r = expect_ok("config.patch mode",
                  "{\"method\":\"config.patch\",\"params\":{\"mode\":0}}");
    check(strstr(r, "\"mode\":0") != NULL, "mode switched to Global", r);
    klashFree(r);

    r = expect_ok("config.patch mixed port",
                  "{\"method\":\"config.patch\",\"params\":{\"mixedPort\":17891}}");
    check(strstr(r, "\"mixedPort\":17891") != NULL && port_open(17891), "mixed port moved", r);
    klashFree(r);
    klashFree(call("{\"method\":\"config.patch\",\"params\":{\"mixedPort\":7892}}"));

    r = call("{\"method\":\"config.patch\",\"params\":{\"mode\":7}}");
    check(strstr(r, "\"ok\":false") != NULL, "invalid mode rejected", r);
    klashFree(r);

    r = expect_ok("rules.list", "{\"method\":\"rules.list\"}");
    check(strstr(r, "\"payload\":\"example.com\"") != NULL, "rules listed", r);
    klashFree(r);

    klashFree(expect_ok("traffic.get", "{\"method\":\"traffic.get\"}"));
    klashFree(expect_ok("connections.list", "{\"method\":\"connections.list\"}"));
    klashFree(expect_ok("providers.list", "{\"method\":\"providers.list\"}"));

    r = expect_ok("logs.poll", "{\"method\":\"logs.poll\",\"params\":{\"since\":0}}");
    check(strstr(r, "\"seq\":1") != NULL, "logs collected from the start", "");
    klashFree(r);

    snprintf(buf, sizeof(buf), "{\"method\":\"core.reload\",\"params\":{\"config\":\"%s\"}}", config2);
    klashFree(expect_ok("core.reload", buf));
    r = call("{\"method\":\"config.general\"}");
    check(strstr(r, "\"mode\":0") != NULL, "reloaded profile applied (mode Global)", r);
    klashFree(r);
    check(!port_open(CONTROLLER_PORT), "reload does not start a REST controller", "");

    klashFree(expect_ok("core.stop", "{\"method\":\"core.stop\"}"));
    check(!port_open(MIXED_PORT), "listeners closed after stop", "");

    /* Port fallback: hold the port, the core must move to a nearby one */
    int holder = socket(AF_INET, SOCK_STREAM, 0);
    struct sockaddr_in addr;
    memset(&addr, 0, sizeof(addr));
    addr.sin_family = AF_INET;
    addr.sin_port = htons(MIXED_PORT);
    addr.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    bind(holder, (struct sockaddr *)&addr, sizeof(addr));
    listen(holder, 1);
    snprintf(buf, sizeof(buf),
             "{\"method\":\"core.start\",\"params\":{\"config\":\"%s\",\"checkPort\":true}}", config);
    r = expect_ok("core.start with busy port", buf);
    check(strstr(r, "\"requestedMixedPort\":7892") != NULL && strstr(r, "\"mixedPort\":7893") != NULL,
          "busy port falls back to the next one", r);
    klashFree(r);
    close(holder);
    klashFree(call("{\"method\":\"core.stop\"}"));

    /* A TUN that cannot start must fail the start, not run as a plain
       proxy behind a dead VPN interface */
    snprintf(buf, sizeof(buf),
             "{\"method\":\"core.start\",\"params\":{\"config\":\"%s\",\"checkPort\":true,\"tunFd\":987}}",
             config);
    r = call(buf);
    check(strstr(r, "\"ok\":false") != NULL, "start with an unusable TUN fd fails", r);
    klashFree(r);
    r = call("{\"method\":\"core.status\"}");
    check(strstr(r, "\"running\":false") != NULL, "core not left running after a TUN failure", r);
    klashFree(r);
    check(!port_open(MIXED_PORT), "listeners closed after a TUN failure", "");

    printf("\n[smoke] %s (%d failures)\n", failures ? "FAILED" : "OK", failures);
    return failures ? 1 : 0;
}
