/*
 * Klash headless smoke test for the embedded mihomo core.
 *
 * Starts the core from a generated config in a scratch home dir and exercises
 * the C ABI surface: proxy listing, group selection, delay test, traffic
 * counters, rules, connections and the REST controller.
 *
 * Build & run: tests/smoke/run_smoke.sh
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdbool.h>
#include <unistd.h>
#include <sys/stat.h>

#include "clash.h"
#include "klash_bridge.h"

#define SMOKE_HOME "/tmp/klash-smoke-home"
#define MIXED_PORT 7892
#define CONTROLLER "127.0.0.1:19090"

static const char *SMOKE_CONFIG =
    "mixed-port: %d\n"
    "external-controller: " CONTROLLER "\n"
    "mode: rule\n"
    "log-level: info\n"
    "ipv6: false\n"
    "profile:\n"
    "  store-selected: true\n"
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
    "rules:\n"
    "  - MATCH,GLaDOS\n";

static int failures = 0;

static void check(int condition, const char *label, const char *extra)
{
    if (extra && extra[0]) {
        printf("%s  %s (%s)\n", condition ? "PASS" : "FAIL", label, extra);
    } else {
        printf("%s  %s\n", condition ? "PASS" : "FAIL", label);
    }
    if (!condition) {
        failures++;
    }
}

static void log_cb(const char *payload)
{
    printf("[core] %s", payload);
}

/* Runs a shell command and returns its trimmed stdout (malloc'd). */
static char *capture(const char *cmd)
{
    FILE *p = popen(cmd, "r");
    if (!p) {
        return strdup("");
    }
    static char buf[4096];
    size_t n = fread(buf, 1, sizeof(buf) - 1, p);
    int status = pclose(p);
    buf[n] = '\0';
    while (n > 0 && (buf[n - 1] == '\n' || buf[n - 1] == '\r')) {
        buf[--n] = '\0';
    }
    (void)status;
    return strdup(buf);
}

static void check_contains(const char *haystack, const char *needle,
                           const char *label)
{
    check(haystack && strstr(haystack, needle) != NULL, label, needle);
}

int main(void)
{
    klash_set_log_info(log_cb);
    klash_set_log_error(log_cb);
    klash_set_log_warn(log_cb);
    klash_set_log_debug(log_cb);
    klash_set_log_verbose(log_cb);
    redirectLogToKlash();

    mkdir(SMOKE_HOME, 0755);
    setClashHomeDir((char *)SMOKE_HOME);
    initClashCore();

    char cfgpath[512];
    snprintf(cfgpath, sizeof(cfgpath), "%s/config.yaml", SMOKE_HOME);
    FILE *f = fopen(cfgpath, "w");
    if (!f) {
        fprintf(stderr, "cannot write %s\n", cfgpath);
        return 2;
    }
    fprintf(f, SMOKE_CONFIG, MIXED_PORT);
    fclose(f);

    char *res = run(0, 0);
    printf("[smoke] run() => %s\n", res);
    check(res != NULL && res[0] == '{', "core started (run returns JSON)", res);

    char version_buf[128];
    {
        char *v = getClashVersion();
        snprintf(version_buf, sizeof(version_buf), "%s", v ? v : "?");
        free(v);
    }
    printf("[smoke] core version: %s\n", version_buf);

    usleep(800 * 1000); /* let inbounds and REST come up */

    /* --- proxies --- */
    uint64_t count = getProxiesCount();
    char countbuf[32];
    snprintf(countbuf, sizeof(countbuf), "%llu", (unsigned long long)count);
    check(count >= 5, "proxies listed", countbuf);

    char *gladosNow = getProxyNow((char *)"GLaDOS");
    check(gladosNow && strcmp(gladosNow, "DIRECT") == 0,
          "group GLaDOS defaults to DIRECT", gladosNow);
    free(gladosNow);

    char *typeStr = getProxyTypeString((char *)"GLaDOS");
    check(typeStr && strcmp(typeStr, "Selector") == 0,
          "GLaDOS type is Selector", typeStr);
    free(typeStr);

    typeStr = getProxyTypeString((char *)"dummy-hy2");
    check(typeStr && strcmp(typeStr, "Hysteria2") == 0,
          "dummy-hy2 type is Hysteria2 (modern protocol parsed)", typeStr);
    free(typeStr);

    check(getProxyIsGroup((char *)"GLaDOS") == 1, "GLaDOS detected as group",
          NULL);
    check(getProxyIsGroup((char *)"dummy-socks") == 0,
          "dummy-socks not a group", NULL);

    uint64_t members = getProxyGroupCount((char *)"GLaDOS");
    snprintf(countbuf, sizeof(countbuf), "%llu", (unsigned long long)members);
    check(members == 3, "GLaDOS has 3 nodes", countbuf);

    uint64_t foundHy2 = 0, foundSocks = 0;
    for (uint64_t i = 0; i < members; i++) {
        char idxbuf[16];
        snprintf(idxbuf, sizeof(idxbuf), "%llu", (unsigned long long)i);
        uint64_t idx = i;
        char *name = getProxyGroupProxyAt((char *)"GLaDOS", &idx);
        if (name && strcmp(name, "dummy-hy2") == 0) {
            foundHy2 = 1;
        }
        if (name && strcmp(name, "dummy-socks") == 0) {
            foundSocks = 1;
        }
        free(name);
    }
    check(foundHy2 && foundSocks, "group members enumerated", countbuf);

    /* --- selection --- */
    char *sel = selectProxy((char *)"GLaDOS", (char *)"dummy-socks");
    check(sel && strcmp(sel, "success") == 0, "selectProxy(dummy-socks)", sel);
    free(sel);
    gladosNow = getProxyNow((char *)"GLaDOS");
    check(gladosNow && strcmp(gladosNow, "dummy-socks") == 0,
          "selection persisted", gladosNow);
    free(gladosNow);

    sel = selectProxy((char *)"GLaDOS", (char *)"DIRECT");
    check(sel && strcmp(sel, "success") == 0, "selectProxy(DIRECT)", sel);
    free(sel);
    sel = selectProxy((char *)"GLaDOS", (char *)"not-a-node");
    check(sel && strcmp(sel, "success") != 0, "invalid selection rejected",
          sel ? sel : "");
    free(sel);

    /* --- delay test --- */
    int32_t delay = urlTestDelay((char *)"DIRECT", (char *)"", 5000);
    snprintf(countbuf, sizeof(countbuf), "%d ms", delay);
    check(delay > 0, "urlTestDelay(DIRECT)", countbuf);

    /* --- group delay test --- */
    char *groupJson = urlTestGroup((char *)"GLaDOS", (char *)"", 5000);
    check(groupJson && groupJson[0] == '{' && strstr(groupJson, "DIRECT") != NULL,
          "urlTestGroup(GLaDOS) returns JSON", groupJson);
    free(groupJson);

    /* --- traffic through the mixed port --- */
    char curlcmd[512];
    snprintf(curlcmd, sizeof(curlcmd),
             "curl -sS -o /dev/null -w '%%{http_code}' -m 15 "
             "-x http://127.0.0.1:%d https://www.gstatic.com/generate_204",
             MIXED_PORT);
    char *code = capture(curlcmd);
    check(strcmp(code, "204") == 0, "curl via mixed-port got HTTP 204", code);
    free(code);

    uint64_t up = 0, down = 0;
    getTotalTrafficStatistic(&up, &down);
    snprintf(countbuf, sizeof(countbuf), "up=%llu down=%llu",
             (unsigned long long)up, (unsigned long long)down);
    check(up > 0 && down > 0, "total traffic counted", countbuf);

    getRealtimeTrafficStatistic(&up, &down);
    printf("[smoke] realtime: up=%llu down=%llu\n",
           (unsigned long long)up, (unsigned long long)down);

    /* --- rules --- */
    forceUpdateRules();
    uint64_t rules = getRulesCount();
    snprintf(countbuf, sizeof(countbuf), "%llu", (unsigned long long)rules);
    check(rules >= 1, "rules listed", countbuf);
    {
        uint64_t zero = 0;
        char *ruleType = getRuleTypeStringAt(&zero);
        printf("[smoke] rule[0]: type=%s payload=%s proxy=%s\n", ruleType,
               getRulePayloadAt(&zero), getRuleProxyAt(&zero));
    }

    /* --- connections & providers --- */
    char *conns = getConnectionsSnapshot();
    check(conns && conns[0] == '{', "connections snapshot JSON", conns);
    check(closeConnection((char *)"nonexistent") == 0,
          "closeConnection on unknown id returns false", NULL);

    char *providers = getProxyProvidersJson();
    printf("[smoke] proxy providers: %s\n", providers);
    providers = getRuleProvidersJson();
    printf("[smoke] rule providers: %s\n", providers);
    {
        char *r = updateProvider((char *)"not-a-provider");
        check(r && strcmp(r, "success") != 0, "unknown provider rejected", r);
    }

    /* --- hot config setters --- */
    {
        uint16_t newPort = 17891;
        setConfigMixedPort(&newPort);
        uint16_t current = 0;
        getConfigMixedPort(&current);
        snprintf(countbuf, sizeof(countbuf), "%d", current);
        check(current == 17891, "setConfigMixedPort hot applied", countbuf);

        uint16_t restore = 7892;
        setConfigMixedPort(&restore);
        getConfigMixedPort(&current);
        snprintf(countbuf, sizeof(countbuf), "%d", current);
        check(current == 7892, "port restored", countbuf);
    }

    /* --- REST controller --- */
    char restcmd[512];
    snprintf(restcmd, sizeof(restcmd),
             "curl -s -m 5 http://" CONTROLLER "/version");
    char *ver = capture(restcmd);
    check_contains(ver, "version", "REST /version responds");
    free(ver);

    snprintf(restcmd, sizeof(restcmd),
             "curl -s -m 5 http://" CONTROLLER "/proxies | grep -q GLaDOS");
    int rc = system(restcmd);
    check(rc == 0, "REST /proxies contains GLaDOS", NULL);

    /* --- explicit config file switching (profiles) --- */
    {
        char altPath[512];
        snprintf(altPath, sizeof(altPath), "%s/config-alt.yaml", SMOKE_HOME);
        FILE *af = fopen(altPath, "w");
        if (af) {
            fprintf(af, "mixed-port: 17890\nmode: global\nlog-level: info\n");
            fclose(af);

            setClashConfigFile(altPath);
            char *res2 = run(true, false);
            check(res2 && res2[0] == '{', "run() with explicit config path", res2);
            free(res2);

            uint16_t mixed = 0;
            getConfigMixedPort(&mixed);
            snprintf(countbuf, sizeof(countbuf), "%d", mixed);
            check(mixed == 17890, "explicit config applied (mixed-port)", countbuf);

            int32_t mode = -1;
            getConfigTunnelMode(&mode);
            snprintf(countbuf, sizeof(countbuf), "%d (expect Global=0)", mode);
            check(mode == 0, "explicit config applied (mode Global)", countbuf);
        }
    }


    printf("\n[smoke] %s (%d failure%s)\n", failures == 0 ? "OK" : "FAILED",
           failures, failures == 1 ? "" : "s");
    return failures == 0 ? 0 : 1;
}
