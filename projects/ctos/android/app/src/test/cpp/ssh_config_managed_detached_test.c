/* Reuse the complete detached baseline and its managed-region/effect observers.
 * Both files are build inputs. The renamed baseline runs before this matrix. */
#define main ctos_detached_baseline_main
#define __wrap_mlock baseline_mlock
#define __wrap_madvise baseline_madvise
#include "ssh_config_detached_test.c"
#undef __wrap_madvise
#undef __wrap_mlock
#undef main
#include "ssh_config_handle.h"
#include <sys/resource.h>
#include <sys/wait.h>

#ifdef CTOS_CONFIG_TEST_DIRECT_KEYWORD_WRAP
static int bypass_jump_keyword, bypassed_jump_keywords;
static char bypassed_jump_raw[256];
int __real_ctos_config_direct_keyword(const char *, int, int, char **, const char *);
int __wrap_ctos_config_direct_keyword(const char *keyword, int active, int count,
    char **args, const char *raw) {
    if (bypass_jump_keyword && active && strcmp(keyword, "proxyjump") == 0) {
        bypassed_jump_keywords++;
        CHECK(raw != NULL && strlen(raw) < sizeof(bypassed_jump_raw));
        memcpy(bypassed_jump_raw, raw, strlen(raw) + 1);
        return 0;
    }
    return __real_ctos_config_direct_keyword(keyword, active, count, args, raw);
}
#endif

static unsigned int protected_regions, locked_regions;
static ctos_ssh_config_token cancel_during_lock;
static void *cancel_token(void *p) {
    ctos_ssh_config_token token = *(ctos_ssh_config_token *)p;
    CHECK(ctos_ssh_config_handle_cancel(token) == 0); return NULL;
}
int __wrap_madvise(void *p, size_t n, int advice) {
    int result = baseline_madvise(p, n, advice);
    if (observe && advice == MADV_DONTDUMP && result == 0) protected_regions++;
    return result;
}
int __wrap_mlock(const void *p, size_t n) {
    int result = baseline_mlock(p, n);
    if (mapping_index(p) < 256 && result == 0) locked_regions++;
    if (cancel_during_lock != 0) {
        pthread_t t; CHECK(pthread_create(&t, NULL, cancel_token, &cancel_during_lock) == 0);
        CHECK(pthread_join(t, NULL) == 0); cancel_during_lock = 0;
    }
    return result;
}
struct source_wire { unsigned char *p; size_t n, capacity; };
static void append(struct source_wire *w, const void *p, size_t n) {
    CHECK(n <= w->capacity - w->n);
    if (n != 0) memcpy(w->p + w->n, p, n);
    w->n += n;
}
static void number(struct source_wire *w, uint32_t n) {
    unsigned char bytes[] = {n >> 24, n >> 16, n >> 8, n}; append(w, bytes, 4);
}
static uint32_t value(const unsigned char *p) { return (uint32_t)p[0] << 24 | (uint32_t)p[1] << 16 | (uint32_t)p[2] << 8 | p[3]; }
static void replace(struct source_wire *w, size_t offset, uint32_t n) {
    CHECK(offset + 4 <= w->n); unsigned char *p = w->p + offset;
    p[0] = n >> 24; p[1] = n >> 16; p[2] = n >> 8; p[3] = n;
}
static struct source_wire wire_new(unsigned int count, unsigned int opens, unsigned int bytes, unsigned int lines) {
    struct source_wire w = {.p = malloc(2 * CTOS_SSH_VIEW_FILE_BYTES), .capacity = 2 * CTOS_SSH_VIEW_FILE_BYTES};
    CHECK(w.p != NULL);
    number(&w, 0x43534449U); number(&w, 1); number(&w, count);
    number(&w, opens); number(&w, bytes); number(&w, lines); return w;
}
static void record(struct source_wire *w, unsigned int type, const char *path, const char *body) {
    size_t n = body == NULL ? 0 : strlen(body);
    number(w, type); number(w, (uint32_t)strlen(path)); append(w, path, strlen(path));
    number(w, (uint32_t)n); append(w, body, n);
}
static struct source_wire one(const char *body) {
    struct source_wire w = wire_new(1, 1024, CTOS_SSH_IO_READ_BYTES, CTOS_SSH_CONFIG_LINES);
    record(&w, CTOS_SSH_CONFIG, "alternate/root", body); return w;
}
static void drop(struct source_wire *w) { memset(w->p, 0, w->capacity); free(w->p); memset(w, 0, sizeof(*w)); }
struct copy_context {
    struct source_wire *source, *request;
    ctos_ssh_config_token token;
    unsigned int source_calls, request_calls;
    int abort_source, abort_request, cancel_source, reenter;
};
static int copy_wire(void *opaque, int request_copy, unsigned char *out, size_t n) {
    struct copy_context *c = opaque;
    CHECK(owned_mapping != NULL && protected_regions > 0 && locked_regions > 0);
    if (request_copy) {
        c->request_calls++; CHECK(c->request != NULL && n == c->request->n);
        if (c->abort_request) { errno = EIO; return -1; }
        memcpy(out, c->request->p, n); return 0;
    }
    c->source_calls++; CHECK(n == c->source->n);
    CHECK(out == (unsigned char *)owned_mapping);
    CHECK(owned_length == n);
    if (c->reenter) {
        int32_t result[5]; uint32_t usage[3];
        CHECK(ctos_ssh_config_handle_run(c->token, result) == 0 && result[0] == 2 && result[4] == EBUSY);
        CHECK(ctos_ssh_config_handle_close(c->token) == -1 && errno == EBUSY);
        CHECK(ctos_ssh_config_handle_destroy(c->token) == -1 && errno == EBUSY);
        CHECK(ctos_ssh_config_handle_usage(c->token, usage) == -1 && errno == EBUSY);
        CHECK(ctos_ssh_config_handle_load_detached(c->token, n, 0, later(), 0, 0, copy_wire, c) == -1 && errno == EBUSY);
        /* This reserve would deadlock if allocation/copy held the registry. */
        ctos_ssh_config_token other = 0;
        CHECK(ctos_ssh_config_handle_reserve_detached(1, &other) == 0);
        CHECK(ctos_ssh_config_handle_close(other) == 0 && ctos_ssh_config_handle_destroy(other) == 0);
    }
    memcpy(out, c->source->p, c->abort_source ? n / 2 : n);
    if (c->cancel_source) {
        pthread_t t; CHECK(pthread_create(&t, NULL, cancel_token, &c->token) == 0);
        CHECK(pthread_join(t, NULL) == 0);
    }
    if (c->abort_source) { errno = EIO; return -1; }
    return 0;
}
static ctos_ssh_config_token reserve(int catalog) {
    ctos_ssh_config_token token = 0;
    CHECK(ctos_ssh_config_handle_reserve_detached(catalog, &token) == 0 && token > 0); return token;
}
static int load(ctos_ssh_config_token token, struct source_wire *w, unsigned int root, struct source_wire *request,
    struct copy_context *context) {
    struct copy_context local = {0};
    if (context == NULL) context = &local;
    context->token = token; context->source = w; context->request = request;
    capture_owned = 1;
    int ret = ctos_ssh_config_handle_load_detached(token, w->n, root, later(), request != NULL,
        request == NULL ? 0 : request->n, copy_wire, context);
    capture_owned = 0; return ret;
}
static void finish_handle(ctos_ssh_config_token token) {
    CHECK(ctos_ssh_config_handle_close(token) == 0);
    CHECK(ctos_ssh_config_handle_close(token) == 0);
    CHECK(ctos_ssh_config_handle_destroy(token) == 0);
}
static void run_ok(ctos_ssh_config_token token, uint32_t opens, uint32_t bytes, uint32_t lines) {
    int32_t result[5]; uint32_t usage[3];
    CHECK(ctos_ssh_config_handle_run(token, result) == 0 && result[0] == 0);
    CHECK(ctos_ssh_config_handle_usage(token, usage) == 0);
    CHECK(usage[0] == opens && usage[1] == bytes && usage[2] == lines);
}
static void basic_registry(void) {
    struct source_wire w = wire_new(3, 10, 1000, 10);
    record(&w, CTOS_SSH_PRIVATE_KEY, "keys/private", NULL);
    record(&w, CTOS_SSH_CONFIG, "orphan", "Host orphan\n");
    record(&w, CTOS_SSH_CONFIG, "alternate/root", "Host selected\n");
    ctos_ssh_config_token token = reserve(1);
    int32_t result[5]; uint32_t usage[3] = {1, 2, 3};
    CHECK(ctos_ssh_config_handle_run(token, result) == 0 && result[0] == 2 && result[4] == EAGAIN);
    CHECK(ctos_ssh_config_handle_usage(token, usage) == -1 && errno == EAGAIN); zeroed(usage, sizeof(usage));
    unsigned int protections = protected_regions, locks = locked_regions;
    struct copy_context context = {.reenter = 1};
    CHECK(load(token, &w, 2, NULL, &context) == 0 && context.source_calls == 1);
    CHECK(protected_regions == protections + 1 && locked_regions == locks + 1);
    CHECK(load(token, &w, 2, NULL, NULL) == -1 && errno == EALREADY);
    memset(w.p, '#', w.n);
    run_ok(token, 1, 14, 1);
    unsigned char catalog[CTOS_SSH_CONFIG_CATALOG_BYTES]; size_t n;
    CHECK(ctos_ssh_config_handle_catalog(token, catalog, &n) == 0);
    CHECK(value(catalog + 24) == 3 && value(catalog + 28) == 1 && value(catalog + 32) == 8);
    CHECK(memcmp(catalog + 36, "selected", 8) == 0);
    finish_handle(token); drop(&w);
    CHECK(ctos_ssh_config_handle_usage(token, usage) == -1 && errno == ENOENT);
}
static void expect_bad(struct source_wire *w, unsigned int root, int expected) {
    ctos_ssh_config_token token = reserve(1);
    CHECK(load(token, w, root, NULL, NULL) == -1 && errno == expected);
    int32_t result[5]; uint32_t usage[3];
    CHECK(ctos_ssh_config_handle_run(token, result) == 0 && result[0] == 2 && result[4] == expected);
    CHECK(ctos_ssh_config_handle_usage(token, usage) == -1 && errno == expected);
    CHECK(ctos_ssh_config_handle_run(token, result) == 0 && result[4] == EALREADY);
    finish_handle(token);
}
static void malformed_wire(void) {
    for (unsigned int field = 0; field < 6; field++) {
        struct source_wire w = one("Host one\n");
        uint32_t bad[] = {0, 2, 129, 1025, CTOS_SSH_IO_READ_BYTES + 1, CTOS_SSH_CONFIG_LINES + 1};
        replace(&w, field * 4, bad[field]); expect_bad(&w, 0, EINVAL); drop(&w);
    }
    struct source_wire w = one("Host one\n"); replace(&w, 8, 0); expect_bad(&w, 0, EINVAL); drop(&w);
    w = one(""); expect_bad(&w, 1, EINVAL); w.n--; expect_bad(&w, 0, EINVAL); drop(&w);
    w = one(""); number(&w, 0); expect_bad(&w, 0, EINVAL); drop(&w);
    const char *paths[] = {"", "../escape", "/absolute", "bad%path", "a//b", "a\nb", "a\302\200b", "a\377b"};
    for (unsigned int i = 0; i < sizeof(paths) / sizeof(paths[0]); i++) {
        w = wire_new(1, 10, 1000, 10); record(&w, CTOS_SSH_CONFIG, paths[i], "");
        expect_bad(&w, 0, EINVAL); drop(&w);
    }
    for (unsigned int type = 0; type <= 6; type++) {
        if (type == CTOS_SSH_CONFIG) continue;
        w = wire_new(1, 10, 1000, 10); record(&w, type, "root", "bad-secret");
        expect_bad(&w, 0, EINVAL); drop(&w);
    }
    for (unsigned int mode = 0; mode < 3; mode++) {
        w = wire_new(2, 10, 1000, 10); record(&w, CTOS_SSH_CONFIG, "root", "");
        record(&w, CTOS_SSH_CONFIG, mode == 0 ? "root" : mode == 1 ? "root/child" : "root/child/deep", "");
        expect_bad(&w, 0, EINVAL); drop(&w);
    }
    w = one(""); replace(&w, 24, CTOS_SSH_KNOWN_HOSTS); expect_bad(&w, 0, EINVAL); drop(&w);
    w = one(""); replace(&w, 28, 513); expect_bad(&w, 0, E2BIG); drop(&w);
    w = one(""); replace(&w, w.n - 4, CTOS_SSH_VIEW_FILE_BYTES + 1); expect_bad(&w, 0, E2BIG); drop(&w);
    w = one(""); size_t original = w.n; w.n = CTOS_SSH_CONFIG_SOURCE_BYTES + 1;
    expect_bad(&w, 0, E2BIG); w.n = original; drop(&w);
}
static struct source_wire request_wire(void) {
    struct source_wire w = {.p = malloc(16384), .capacity = 16384}; CHECK(w.p != NULL);
    number(&w, 0x43534551U); number(&w, 1); number(&w, 2424); number(&w, 1234);
    const char *fields[] = {"alias", "override", "", "local-only", "local.example", "", ""};
    for (unsigned int i = 0; i < 7; i++) { number(&w, (uint32_t)strlen(fields[i])); append(&w, fields[i], strlen(fields[i])); }
    return w;
}
static void request_modes(void) {
    struct source_wire w = one("HostName ACTUAL.EXAMPLE\nUser configured\nPort 2323\n"), r = request_wire();
    ctos_ssh_config_token token = reserve(0);
    CHECK(load(token, &w, 0, &r, NULL) == 0);
    /* Effective mode counts every row, independent of the catalog path. */
    run_ok(token, 1, (uint32_t)strlen("HostName ACTUAL.EXAMPLE\nUser configured\nPort 2323\n"), 3);
    unsigned char summary[CTOS_SSH_CONFIG_SUMMARY_BYTES]; size_t n;
    CHECK(ctos_ssh_config_handle_summary(token, summary, &n) == 0 && value(summary + 12) == 2424);
    finish_handle(token);
    token = reserve(1); CHECK(load(token, &w, 0, &r, NULL) == -1 && errno == EINVAL); finish_handle(token);
    token = reserve(0); CHECK(load(token, &w, 0, NULL, NULL) == -1 && errno == EINVAL); finish_handle(token);
    token = reserve(1);
    CHECK(ctos_ssh_config_handle_load_detached(token, w.n, 0, later(), 0, 1, copy_wire, NULL) == -1 && errno == EINVAL);
    finish_handle(token);
    replace(&r, 0, 0); token = reserve(0); CHECK(load(token, &w, 0, &r, NULL) == -1 && errno == EINVAL); finish_handle(token);
    drop(&w); drop(&r);
}
static void budgets(void) {
    const char *root = "Host one\nInclude child\n", *child = "Host two\n";
    size_t bytes = strlen(root) + strlen(child);
    for (unsigned int mode = 0; mode < 7; mode++) {
        struct source_wire w = wire_new(2, mode == 1 ? 1 : mode == 4 ? 0 : 2,
            mode == 2 ? (unsigned int)bytes - 1 : mode == 5 ? 0 : (unsigned int)bytes,
            mode == 3 ? 2 : mode == 6 ? 0 : 3);
        record(&w, CTOS_SSH_CONFIG, "selected", root); record(&w, CTOS_SSH_CONFIG, ".ssh/child", child);
        ctos_ssh_config_token token = reserve(1); CHECK(load(token, &w, 0, NULL, NULL) == 0);
        if (mode == 0) run_ok(token, 2, (uint32_t)bytes, 3);
        else {
            int32_t result[5]; uint32_t usage[3];
            CHECK(ctos_ssh_config_handle_run(token, result) == 0 && result[0] == 1 && result[1] == CTOS_CONFIG_LIMIT);
            CHECK(ctos_ssh_config_handle_usage(token, usage) == -1); zeroed(usage, sizeof(usage));
        }
        finish_handle(token); drop(&w);
    }
    struct source_wire w = wire_new(1, 1, 0, 0); record(&w, CTOS_SSH_CONFIG, "empty", "");
    ctos_ssh_config_token token = reserve(1); CHECK(load(token, &w, 0, NULL, NULL) == 0); run_ok(token, 1, 0, 0); finish_handle(token); drop(&w);
    w = wire_new(1, 1, 9, 1); record(&w, CTOS_SSH_CONFIG, "exact", "Host one\n");
    token = reserve(1); CHECK(load(token, &w, 0, NULL, NULL) == 0); run_ok(token, 1, 9, 1); finish_handle(token); drop(&w);
    /* Reuse actual usage as the remaining allowance for another selected
     * root. Native counters do not silently reset the whole-job allowance. */
    w = wire_new(2, 3, (unsigned int)(bytes + strlen(child)), 4);
    record(&w, CTOS_SSH_CONFIG, "first", root); record(&w, CTOS_SSH_CONFIG, ".ssh/child", child);
    token = reserve(1); CHECK(load(token, &w, 0, NULL, NULL) == 0);
    run_ok(token, 2, (uint32_t)bytes, 3); uint32_t used[3];
    CHECK(ctos_ssh_config_handle_usage(token, used) == 0); finish_handle(token);
    replace(&w, 12, 3 - used[0]); replace(&w, 16, (uint32_t)(bytes + strlen(child)) - used[1]); replace(&w, 20, 4 - used[2]);
    token = reserve(1); CHECK(load(token, &w, 1, NULL, NULL) == 0); run_ok(token, 1, (uint32_t)strlen(child), 1); finish_handle(token);
    replace(&w, 12, 0); replace(&w, 16, 0); replace(&w, 20, 0);
    token = reserve(1); CHECK(load(token, &w, 1, NULL, NULL) == 0);
    int32_t result[5]; CHECK(ctos_ssh_config_handle_run(token, result) == 0 && result[1] == CTOS_CONFIG_LIMIT);
    finish_handle(token); drop(&w);
}
static void staged_declarations(void) {
    struct source_wire w = wire_new(5, 10, 1000, 10);
    record(&w, CTOS_SSH_KNOWN_HOSTS, "trust", NULL);
    record(&w, CTOS_SSH_CONFIG, "unusual/root", "Host root\nInclude conf/*\nInclude %h\n");
    record(&w, CTOS_SSH_CONFIG, ".ssh/conf/z", "Host zed\n");
    record(&w, CTOS_SSH_CONFIG, ".ssh/conf/a", "Host alpha\n");
    record(&w, CTOS_SSH_CONFIG, "orphan", "Host unvisited\n");
    ctos_ssh_config_token token = reserve(1); CHECK(load(token, &w, 1, NULL, NULL) == 0);
    run_ok(token, 3, (uint32_t)strlen("Host root\nInclude conf/*\nInclude %h\nHost zed\nHost alpha\n"), 5);
    unsigned char catalog[CTOS_SSH_CONFIG_CATALOG_BYTES]; size_t n;
    CHECK(ctos_ssh_config_handle_catalog(token, catalog, &n) == 0);
    CHECK(value(catalog + 12) == 3 && value(catalog + 16) == 3 && value(catalog + 20) == 1);
    CHECK(value(catalog + 24) == 2);
    CHECK(value(catalog + 40) == 4 && value(catalog + 57) == 3);
    finish_handle(token); drop(&w);
}
static void failures_and_cancel(void) {
    struct source_wire w = one("Host retained\n"), request = request_wire();
    for (unsigned int mode = 0; mode < 7; mode++) {
        ctos_ssh_config_token token = reserve(mode == 6 ? 0 : 1);
        struct copy_context context = {0}; int expected = mode < 3 ? ECANCELED : EIO;
        if (mode == 0) CHECK(ctos_ssh_config_handle_cancel(token) == 0);
        if (mode == 1) cancel_during_lock = token;
        if (mode == 2) context.cancel_source = 1;
        if (mode == 3 || mode == 4) context.abort_source = 1;
        if (mode == 5) fail_dump = 1;
        if (mode == 6) context.abort_request = 1;
        CHECK(load(token, &w, 0, mode == 6 ? &request : NULL, &context) == -1 && errno == expected);
        CHECK(mode > 1 || context.source_calls == 0);
        if (mode == 4) {
            fail_unmap = 1; CHECK(ctos_ssh_config_handle_close(token) == -1 && errno == EIO);
            CHECK(ctos_ssh_config_handle_destroy(token) == -1 && errno == EBUSY);
            zeroed(owned_mapping, owned_length);
        }
        int32_t result[5];
        CHECK(ctos_ssh_config_handle_run(token, result) == 0 && result[0] == 2 && result[4] == expected);
        CHECK(ctos_ssh_config_handle_run(token, result) == 0 && result[4] == EALREADY);
        finish_handle(token);
    }
    drop(&w); drop(&request);
}
static void *wrong_handle_owner(void *opaque) {
    ctos_ssh_config_token token = *(ctos_ssh_config_token *)opaque;
    uint32_t usage[3]; int32_t result[5];
    CHECK(ctos_ssh_config_handle_usage(token, usage) == -1 && errno == EPERM);
    CHECK(ctos_ssh_config_handle_run(token, result) == 0 && result[4] == EPERM);
    CHECK(ctos_ssh_config_handle_close(token) == -1 && errno == EPERM);
    CHECK(ctos_ssh_config_handle_destroy(token) == -1 && errno == EPERM);
    return NULL;
}
static void result_lifetime(void) {
    for (unsigned int mode = 0; mode < 3; mode++) {
        struct source_wire w = one("Host lifecycle\n"); ctos_ssh_config_token token = reserve(1);
        CHECK(load(token, &w, 0, NULL, NULL) == 0); run_ok(token, 1, 15, 1);
        if (mode == 0) {
            pthread_t t; CHECK(pthread_create(&t, NULL, wrong_handle_owner, &token) == 0); CHECK(pthread_join(t, NULL) == 0);
            CHECK(ctos_ssh_config_handle_cancel(token) == 0);
        } else if (mode == 1) clock_offset = 60001;
        else CHECK(ctos_ssh_config_handle_close(token) == 0);
        uint32_t usage[3] = {1,2,3};
        CHECK(ctos_ssh_config_handle_usage(token, usage) == -1); zeroed(usage, sizeof(usage));
        finish_handle(token); drop(&w); clock_offset = 0;
    }
}
static struct source_wire direct_request(const char *alias, const char *user) {
    struct source_wire w = {.p = malloc(16384), .capacity = 16384}; CHECK(w.p != NULL);
    number(&w, 0x43534551U); number(&w, 1); number(&w, 0); number(&w, 1234);
    const char *fields[] = {alias, user, "", "local-only", "local.example", "", ""};
    for (unsigned int i = 0; i < 7; i++) { number(&w, (uint32_t)strlen(fields[i])); append(&w, fields[i], strlen(fields[i])); }
    return w;
}
static void direct_text(const unsigned char **cursor, const char *expected) {
    size_t n = strlen(expected);
    CHECK(value(*cursor) == n && memcmp(*cursor + 4, expected, n) == 0);
    *cursor += 4 + n;
}
static void profile_plans(void) {
    char body[4096] = {0}, line[512];
    const char *hints[2] = {"/home/source/.ssh/key one", "/home/source/.ssh/key-two"};
    for (unsigned int i = 0; i < 6; i++) {
        snprintf(line, sizeof(line), "Host host%u\n HostName server%u.example\n User user%u\n Port %u\n IdentityFile \"%s\"\n",
            i, i, i, 2200 + i, hints[i % 2]); strcat(body, line);
    }
    strcat(body, "Host *\n UserKnownHostsFile ~/.ssh/known_hosts\n");
    unsigned char out[CTOS_SSH_CONFIG_DIRECT_BYTES]; size_t n;
    for (unsigned int i = 0; i < 6; i++) {
        char alias[32], host[32], user[32]; snprintf(alias, sizeof(alias), "host%u", i);
        snprintf(host, sizeof(host), "server%u.example", i); snprintf(user, sizeof(user), "user%u", i);
        struct source_wire source = wire_new(2, 1024, CTOS_SSH_IO_READ_BYTES, CTOS_SSH_CONFIG_LINES);
        record(&source, CTOS_SSH_CONFIG, ".ssh/config", body);
        record(&source, CTOS_SSH_KNOWN_HOSTS, ".ssh/known_hosts", NULL);
        struct source_wire request = direct_request(alias, ""); ctos_ssh_config_token token = 0;
        CHECK(ctos_ssh_config_handle_reserve_profile_direct(&token) == 0);
        CHECK(load(token, &source, 0, &request, NULL) == 0); int32_t outcome[5]; CHECK(ctos_ssh_config_handle_run(token, outcome) == 0 && outcome[0] == 0);
        CHECK(ctos_ssh_config_handle_direct_plan(token, out, &n) == -1 && n == 0);
        CHECK(ctos_ssh_config_handle_profile_direct_plan(token, out, &n) == 0);
        CHECK(value(out) == 0x43535050 && value(out + 4) == 6 && value(out + 8) == 2200 + i);
        CHECK(value(out + 16) == 1 && value(out + 24) == 1 && value(out + 64) == 1 && value(out + 68) == 1);
        CHECK(value(out + 36) == 0 && value(out + 40) == 3);
        const unsigned char *cursor = out + 88;
        direct_text(&cursor, alias); direct_text(&cursor, host); direct_text(&cursor, user);
        direct_text(&cursor, hints[i % 2]); direct_text(&cursor, ".ssh/known_hosts");
        CHECK((size_t)(cursor - out) == n);
        CHECK(ctos_ssh_config_handle_cancel(token) == 0);
        CHECK(ctos_ssh_config_handle_profile_direct_plan(token, out, &n) == -1 && n == 0);
        finish_handle(token); drop(&source); drop(&request);
    }
    const char *extras[] = {"", "IdentityFile none\n", "IdentityFile relative/key\nIdentityFile ${KEY}/%h\n",
        "PubkeyAuthentication no\n", "ProxyJump none\n", "Include missing\n", "UserKnownHostsFile /home/source/known\n",
        "StrictHostKeyChecking no\n", "LocalCommand echo forbidden\n", "ProxyJump jump.invalid\n",
        "ProxyJump user@none\n", "ProxyJump none:2222\n", "ProxyJump other,none\n", NULL};
    for (unsigned int i = 0; extras[i]; i++) {
        snprintf(body, sizeof(body), "Host target\n HostName server.example\n User remote\n%sUserKnownHostsFile ~/.ssh/known_hosts\n", extras[i]);
        struct source_wire source = one(body), request = direct_request("target", "");
        ctos_ssh_config_token token = 0; CHECK(ctos_ssh_config_handle_reserve_profile_direct(&token) == 0);
        CHECK(load(token, &source, 0, &request, NULL) == 0); int32_t outcome[5];
        CHECK(ctos_ssh_config_handle_run(token, outcome) == 0);
        if (i < 5) {
            CHECK(outcome[0] == 0 && ctos_ssh_config_handle_profile_direct_plan(token, out, &n) == 0);
            CHECK(value(out + 64) == (i == 2 ? 2 : 0));
            if (i == 3) CHECK(value(out + 16) == 0);
        } else CHECK(outcome[0] != 0 && ctos_ssh_config_handle_profile_direct_plan(token, out, &n) == -1 && n == 0);
        finish_handle(token); drop(&source); drop(&request);
    }
}
static void profile_forwards(void) {
    const char *body = "Host target\n HostName target.example\n User remote\n"
        " LocalForward 127.0.0.1:8080 dest.internal:80\n"
        " DynamicForward 1080\n"
        " RemoteForward 9000 rhost.internal:90\n"
        " UserKnownHostsFile ~/.ssh/known_hosts\n";
    struct source_wire source = wire_new(2, 1024, CTOS_SSH_IO_READ_BYTES, CTOS_SSH_CONFIG_LINES);
    record(&source, CTOS_SSH_CONFIG, ".ssh/config", body);
    record(&source, CTOS_SSH_KNOWN_HOSTS, ".ssh/known_hosts", NULL);
    struct source_wire request = direct_request("target", "");
    ctos_ssh_config_token token = 0;
    CHECK(ctos_ssh_config_handle_reserve_profile_direct(&token) == 0);
    CHECK(load(token, &source, 0, &request, NULL) == 0);
    int32_t outcome[5];
    CHECK(ctos_ssh_config_handle_run(token, outcome) == 0 && outcome[0] == 0);
    unsigned char out[CTOS_SSH_CONFIG_DIRECT_BYTES]; size_t n = 0;
    CHECK(ctos_ssh_config_handle_profile_direct_plan(token, out, &n) == 0);
    CHECK(value(out + 4) == 6 && value(out + 72) == 3 && value(out + 76) == 0
        && value(out + 80) == 0 && value(out + 84) == 0);
    const unsigned char *cursor = out + 88;
    direct_text(&cursor, "target"); direct_text(&cursor, "target.example"); direct_text(&cursor, "remote");
    direct_text(&cursor, ".ssh/known_hosts");
    CHECK(value(cursor) == 1 && value(cursor + 4) == 1 && value(cursor + 8) == 8080 && value(cursor + 12) == 80);
    cursor += 16; direct_text(&cursor, "127.0.0.1"); direct_text(&cursor, "dest.internal");
    CHECK(value(cursor) == 2 && value(cursor + 4) == 0 && value(cursor + 8) == 1080 && value(cursor + 12) == 0);
    cursor += 16; direct_text(&cursor, ""); direct_text(&cursor, "");
    CHECK(value(cursor) == 3 && value(cursor + 4) == 0 && value(cursor + 8) == 9000 && value(cursor + 12) == 90);
    cursor += 16; direct_text(&cursor, ""); direct_text(&cursor, "rhost.internal");
    CHECK((size_t)(cursor - out) == n);
    finish_handle(token); drop(&source); drop(&request);
}
static void profile_encoding_limit(void) {
    struct ctos_ssh_config_direct_plan *plan = calloc(1, sizeof(*plan)); CHECK(plan != NULL);
    memset(plan->summary.alias, 'a', 255); memset(plan->summary.hostname, 'b', 255);
    memset(plan->summary.user, 'c', 255);
    plan->identity_hint_count = CTOS_SSH_CONFIG_LIST;
    plan->hostfile_count = CTOS_SSH_CONFIG_HOSTFILES;
    for (unsigned int i = 0; i < plan->identity_hint_count; i++)
        memset(plan->identity_hints[i], 'i', 512);
    for (unsigned int i = 0; i < plan->hostfile_count; i++)
        memset(plan->user_hostfiles[i], 'h', 512);
    plan->forward_count = CTOS_SSH_CONFIG_FORWARDS;
    for (unsigned int i = 0; i < plan->forward_count; i++) {
        plan->forwards[i].type = CTOS_CONFIG_FORWARD_LOCAL;
        plan->forwards[i].listen_host_set = 1;
        memset(plan->forwards[i].listen_host, 'l', CTOS_SSH_CONFIG_NAME_BYTES);
        memset(plan->forwards[i].connect_host, 'c', CTOS_SSH_CONFIG_NAME_BYTES);
        plan->forwards[i].listen_port = 1;
        plan->forwards[i].connect_port = 1;
    }
    unsigned char *buffer = malloc(CTOS_SSH_CONFIG_DIRECT_BYTES + 2U); CHECK(buffer != NULL);
    memset(buffer, 0xa5, CTOS_SSH_CONFIG_DIRECT_BYTES + 2U);
    size_t size = 0;
    CHECK(ctos_ssh_config_handle_test_profile_encode(plan, buffer + 1, &size) == 0);
    CHECK(size == CTOS_SSH_CONFIG_DIRECT_BYTES && buffer[0] == 0xa5 && buffer[size + 1U] == 0xa5);
    CHECK(value(buffer + 1) == 0x43535050U && value(buffer + 5) == 6);
    plan->identity_hint_count++;
    size = 42; CHECK(ctos_ssh_config_handle_test_profile_encode(plan, buffer + 1, &size) == -1 && size == 0);
    CHECK(buffer[0] == 0xa5 && buffer[CTOS_SSH_CONFIG_DIRECT_BYTES + 1U] == 0xa5);
    free(buffer); free(plan);
}
static void profile_routes(void) {
    const char *body = "Host target\n HostName target.example\n User targetuser\n ProxyJump alice@one:2201,two\n"
        "Host one\n HostName first.example\n IdentityFile /source/first\n PasswordAuthentication no\n"
        "Host two\n HostName second.example\n User bob\n Port 2202\n IdentityFile /source/second\n"
        "Host *\n UserKnownHostsFile ~/.ssh/known_hosts\n";
    struct source_wire source = wire_new(2, 1024, CTOS_SSH_IO_READ_BYTES, CTOS_SSH_CONFIG_LINES);
    record(&source, CTOS_SSH_CONFIG, ".ssh/config", body);
    record(&source, CTOS_SSH_KNOWN_HOSTS, ".ssh/known_hosts", NULL);
    struct source_wire request = direct_request("target", "");
    ctos_ssh_config_token token = 0;
    CHECK(ctos_ssh_config_handle_reserve_profile_route(&token) == 0 && token != 0);
    CHECK(load(token, &source, 0, &request, NULL) == 0);
    int32_t outcome[5]; CHECK(ctos_ssh_config_handle_run(token, outcome) == 0 && outcome[0] == 0);
    unsigned char *out = calloc(CTOS_SSH_CONFIG_ROUTE_BYTES, 1); CHECK(out != NULL);
    size_t n = 0; CHECK(ctos_ssh_config_handle_profile_route(token, out, &n) == 0);
    CHECK(value(out) == 0x43535250U && value(out + 4) == 1 && value(out + 8) == 3);
    const unsigned char *cursor = out + 12;
    const char *aliases[] = {"one", "two", "target"};
    const char *hosts[] = {"first.example", "second.example", "target.example"};
    const char *users[] = {"alice", "bob", "targetuser"};
    const char *hints[] = {"/source/first", "/source/second"};
    unsigned int ports[] = {2201, 2202, 22};
    for (unsigned int i = 0; i < 3; i++) {
        unsigned int bytes = value(cursor); cursor += 4;
        CHECK(bytes >= 88 && bytes <= CTOS_SSH_CONFIG_DIRECT_BYTES);
        const unsigned char *entry = cursor;
        CHECK(value(entry) == 0x43535050U && value(entry + 4) == 6 && value(entry + 8) == ports[i]);
        CHECK(value(entry + 52) == (i < 2 ? 1U : 0U));
        CHECK(value(entry + 64) == (i < 2 ? 1U : 0U) && value(entry + 68) == 1);
        if (i == 0) CHECK(value(entry + 20) == 0);
        cursor += 88; direct_text(&cursor, aliases[i]); direct_text(&cursor, hosts[i]); direct_text(&cursor, users[i]);
        if (i < 2) direct_text(&cursor, hints[i]);
        direct_text(&cursor, ".ssh/known_hosts");
        CHECK((size_t)(cursor - entry) == bytes);
    }
    CHECK((size_t)(cursor - out) == n);
    unsigned char direct[CTOS_SSH_CONFIG_DIRECT_BYTES]; size_t direct_n = 1;
    CHECK(ctos_ssh_config_handle_profile_direct_plan(token, direct, &direct_n) == -1 && direct_n == 0);
    CHECK(ctos_ssh_config_handle_cancel(token) == 0);
    CHECK(ctos_ssh_config_handle_profile_route(token, out, &n) == -1 && n == 0);
    zeroed(out, CTOS_SSH_CONFIG_ROUTE_BYTES);
    fail_unmap = 1; CHECK(ctos_ssh_config_handle_close(token) == -1 && errno == EIO);
    CHECK(ctos_ssh_config_handle_destroy(token) == -1 && errno == EBUSY);
    finish_handle(token); free(out); drop(&source); drop(&request);

    const char *bad = "Host target\n ProxyJump one\nHost one\n LocalForward 3300 example:22\nHost *\n UserKnownHostsFile ~/.ssh/known_hosts\n";
    source = one(bad); request = direct_request("target", ""); token = 0;
    CHECK(ctos_ssh_config_handle_reserve_profile_route(&token) == 0);
    CHECK(load(token, &source, 0, &request, NULL) == 0);
    CHECK(ctos_ssh_config_handle_run(token, outcome) == 0 && outcome[0] != 0);
    out = calloc(CTOS_SSH_CONFIG_ROUTE_BYTES, 1); CHECK(out != NULL); n = 1;
    CHECK(ctos_ssh_config_handle_profile_route(token, out, &n) == -1 && n == 0);
    finish_handle(token); free(out); drop(&source); drop(&request);

    const char *none_spellings[] = {"none", "none # comment"};
    for (unsigned int i = 0; i < 2; i++) {
        char text[1024]; snprintf(text, sizeof(text), "Host target\n HostName target.example\n User remote\n"
            " ProxyJump %s\nHost none\n HostName jump.example\n User hop\n"
            "Host *\n UserKnownHostsFile ~/.ssh/known_hosts\n", none_spellings[i]);
        source = one(text); request = direct_request("target", ""); token = 0;
        CHECK(ctos_ssh_config_handle_reserve_profile_route(&token) == 0);
        CHECK(load(token, &source, 0, &request, NULL) == 0);
        CHECK(ctos_ssh_config_handle_run(token, outcome) == 0 && outcome[0] == 0);
        out = calloc(CTOS_SSH_CONFIG_ROUTE_BYTES, 1); CHECK(out != NULL); n = 0;
        CHECK(ctos_ssh_config_handle_profile_route(token, out, &n) == 0);
        CHECK(value(out + 8) == (i == 0 ? 1U : 2U));
        const unsigned char *entry = out + 16, *item = entry + 88;
        direct_text(&item, i == 0 ? "target" : "none");
        direct_text(&item, i == 0 ? "target.example" : "jump.example");
        direct_text(&item, i == 0 ? "remote" : "hop");
        finish_handle(token); free(out); drop(&source); drop(&request);
    }
}
static void direct_plans(void) {
    const char *body = "Host ignored\n ProxyJump jump.invalid\nHost target !excluded\n"
        " HostName TARGET.EXAMPLE\n User remote\n Port 2207\n Include direct.conf\n"
        " IdentityFile ~/.ssh/id_one\n IdentityFile %d/.ssh/id_two\n UserKnownHostsFile ~/.ssh/known_hosts\n"
        " IdentitiesOnly yes\n PasswordAuthentication no\n ConnectTimeout 5\n RequestTTY force\n"
        " StrictHostKeyChecking yes\nHost *\n Port 22\n";
    struct source_wire w = wire_new(6, 1024, CTOS_SSH_IO_READ_BYTES, CTOS_SSH_CONFIG_LINES);
    record(&w, CTOS_SSH_CONFIG, ".ssh/config", body);
    record(&w, CTOS_SSH_CONFIG, ".ssh/direct.conf", "User ignored-second\nIdentityFile ~/.ssh/id_include\n");
    record(&w, CTOS_SSH_PRIVATE_KEY, ".ssh/id_include", NULL);
    record(&w, CTOS_SSH_PRIVATE_KEY, ".ssh/id_one", NULL);
    record(&w, CTOS_SSH_PRIVATE_KEY, ".ssh/id_two", NULL);
    record(&w, CTOS_SSH_KNOWN_HOSTS, ".ssh/known_hosts", NULL);
    struct source_wire request = direct_request("target", "");
    ctos_ssh_config_token token = 0;
    CHECK(ctos_ssh_config_handle_reserve_direct(&token) == 0 && token > 0);
    unsigned char *plan = malloc(CTOS_SSH_CONFIG_DIRECT_BYTES); CHECK(plan != NULL);
    size_t size = 123;
    memset(plan, 0xa5, CTOS_SSH_CONFIG_DIRECT_BYTES);
    CHECK(ctos_ssh_config_handle_direct_plan(token, plan, &size) == -1 && size == 0);
    zeroed(plan, CTOS_SSH_CONFIG_DIRECT_BYTES);
    CHECK(load(token, &w, 0, &request, NULL) == 0);
    int32_t outcome[5];
    CHECK(ctos_ssh_config_handle_run(token, outcome) == 0 && outcome[0] == 0);
    CHECK(ctos_ssh_config_handle_direct_plan(token, plan, &size) == 0);
    CHECK(value(plan) == 0x43534350U && value(plan + 4) == 6 && value(plan + 8) == 2207);
    CHECK(value(plan + 12) == 1 && value(plan + 16) == 1 && value(plan + 20) == 0);
    CHECK(value(plan + 24) == 1 && value(plan + 36) == 0 && value(plan + 40) == 3
        && value(plan + 44) == 0x00010200U && value(plan + 48) == 5000 && value(plan + 52) == 3
        && value(plan + 56) == 2 && value(plan + 60) == 0);
    CHECK(value(plan + 64) == 3 && value(plan + 68) == 1);
    const unsigned char *cursor = plan + 88;
    direct_text(&cursor, "target"); direct_text(&cursor, "target.example"); direct_text(&cursor, "remote");
    direct_text(&cursor, ".ssh/id_include"); direct_text(&cursor, ".ssh/id_one"); direct_text(&cursor, ".ssh/id_two");
    direct_text(&cursor, ".ssh/known_hosts"); CHECK((size_t)(cursor - plan) == size);
    CHECK(ctos_ssh_config_handle_direct_plan_live(token) == 0);
    CHECK(ctos_ssh_config_handle_cancel(token) == 0);
    CHECK(ctos_ssh_config_handle_direct_plan(token, plan, &size) == -1 && errno == ECANCELED && size == 0);
    zeroed(plan, CTOS_SSH_CONFIG_DIRECT_BYTES); finish_handle(token); drop(&request); drop(&w);

    const char *refused[] = {"ProxyJump jump.invalid", "ProxyJump user@none", "ProxyJump none:2222",
        "ProxyJump other,none", "RemoteCommand id",
        "Ciphers aes128-ctr", "HostKeyAlias alternate", "PubkeyAuthentication host-bound",
        "IdentityFile relative/key", "IdentityFile /home/owner/key", "IdentityFile ~/.ssh/../escape",
        "IdentityFile ~/.ssh/%Q", "SetEnv TOKEN=value", "ForwardAgent yes", "LocalCommand id"};
    for (unsigned int i = 0; i < sizeof(refused) / sizeof(refused[0]); i++) {
        char text[1024]; snprintf(text, sizeof(text), "Host target\n HostName target.example\n User remote\n %s\n", refused[i]);
        w = one(text); request = direct_request("target", "");
        CHECK(ctos_ssh_config_handle_reserve_direct(&token) == 0);
        CHECK(load(token, &w, 0, &request, NULL) == 0);
        CHECK(ctos_ssh_config_handle_run(token, outcome) == 0 && outcome[0] == 1 && outcome[2] == 1 && outcome[3] == 4);
        CHECK(ctos_ssh_config_handle_direct_plan(token, plan, &size) == -1 && size == 0);
        zeroed(plan, CTOS_SSH_CONFIG_DIRECT_BYTES);
        finish_handle(token); drop(&request); drop(&w);
    }
    w = wire_new(3, 1024, CTOS_SSH_IO_READ_BYTES, CTOS_SSH_CONFIG_LINES);
    record(&w, CTOS_SSH_CONFIG, ".ssh/config", "Host target\n HostName target.example\n User remote\n"
        " IdentityFile \"~/.ssh/key 'single' \\\"double\\\" space\"\n"
        " UserKnownHostsFile ~/.ssh/known_hosts\n");
    record(&w, CTOS_SSH_PRIVATE_KEY, ".ssh/key 'single' \"double\" space", NULL);
    record(&w, CTOS_SSH_KNOWN_HOSTS, ".ssh/known_hosts", NULL);
    request = direct_request("target", "");
    CHECK(ctos_ssh_config_handle_reserve_direct(&token) == 0);
    CHECK(load(token, &w, 0, &request, NULL) == 0);
    CHECK(ctos_ssh_config_handle_run(token, outcome) == 0 && outcome[0] == 0);
    CHECK(ctos_ssh_config_handle_direct_plan(token, plan, &size) == 0);
    CHECK(value(plan + 64) == 1 && value(plan + 68) == 1);
    cursor = plan + 88;
    direct_text(&cursor, "target"); direct_text(&cursor, "target.example"); direct_text(&cursor, "remote");
    direct_text(&cursor, ".ssh/key 'single' \"double\" space");
    direct_text(&cursor, ".ssh/known_hosts"); CHECK((size_t)(cursor - plan) == size);
    finish_handle(token); drop(&request); drop(&w);

    w = one("Host target\n IdentityFile ~/.ssh/id_one\n"); request = direct_request("target", "explicit-user");
    token = reserve(0); CHECK(load(token, &w, 0, &request, NULL) == 0);
    CHECK(ctos_ssh_config_handle_run(token, outcome) == 0 && outcome[0] == 0);
    CHECK(ctos_ssh_config_handle_direct_plan(token, plan, &size) == -1 && errno == EINVAL && size == 0);
    finish_handle(token); drop(&request); drop(&w); free(plan);
}

static void direct_proxyjump_none_policy(void) {
    const struct {
        const char *fragment, *include_body;
        int allowed;
    } cases[] = {
        {"ProxyJump none\n", "", 1},
        {"ProxyJump NONE \t\n", "", 1},
        {"ProxyJump=none\n", "", 1},
        {"ProxyJump none\n ProxyJump NONE\n", "", 1},
        {"Include part\n", "ProxyJump none\n", 1},
        {"Match host target.example\n ProxyJump none\n", "", 1},
        {"Match final\n ProxyJump none\n", "", 1},
        {"Host unrelated\n ProxyJump user@none\n", "", 1},
        {"Match host unrelated\n ProxyJump user@none\n", "", 1},
        {"ProxyJump user@none\n", "", 0},
        {"ProxyJump none:22\n", "", 0},
        {"ProxyJump ssh://none\n", "", 0},
        {"ProxyJump none,other\n", "", 0},
        {"ProxyJump other,none\n", "", 0},
        {"ProxyJump none # comment\n", "", 0},
        {"ProxyJump \"none\"\n", "", 0},
        {"ProxyJump 'none'\n", "", 0},
        {"ProxyJump none other\n", "", 0},
        {"ProxyJump none\n ProxyJump user@none\n", "", 0},
        {"ProxyJump user@none\n ProxyJump none\n", "", 0},
        {"Include part\n", "ProxyJump none # comment\n", 0},
        {"Match host target.example\n ProxyJump none:22\n", "", 0},
        {"Match final\n ProxyJump none:22\n", "", 0},
    };
    for (unsigned int profile = 0; profile < 2; profile++) {
        for (unsigned int i = 0; i < sizeof(cases) / sizeof(cases[0]); i++) {
            case_index = 10000 + profile * 100 + i;
            char body[2048];
            snprintf(body, sizeof(body), "Host target\n HostName target.example\n User remote\n"
                " UserKnownHostsFile ~/.ssh/known_hosts\n %s", cases[i].fragment);
            struct source_wire source = wire_new(3, 1024, CTOS_SSH_IO_READ_BYTES, CTOS_SSH_CONFIG_LINES);
            record(&source, CTOS_SSH_CONFIG, ".ssh/config", body);
            record(&source, CTOS_SSH_CONFIG, ".ssh/part", cases[i].include_body);
            record(&source, CTOS_SSH_KNOWN_HOSTS, ".ssh/known_hosts", NULL);
            struct source_wire request = direct_request("target", "");
            ctos_ssh_config_token token = 0;
            CHECK((profile ? ctos_ssh_config_handle_reserve_profile_direct(&token)
                : ctos_ssh_config_handle_reserve_direct(&token)) == 0);
            CHECK(load(token, &source, 0, &request, NULL) == 0);
            int32_t outcome[5]; CHECK(ctos_ssh_config_handle_run(token, outcome) == 0);
            unsigned char plan[CTOS_SSH_CONFIG_DIRECT_BYTES]; size_t n = 123;
            int result = profile ? ctos_ssh_config_handle_profile_direct_plan(token, plan, &n)
                : ctos_ssh_config_handle_direct_plan(token, plan, &n);
            if (cases[i].allowed) {
                CHECK(outcome[0] == 0 && result == 0 && value(plan + 8) == 22);
                const unsigned char *cursor = plan + 88;
                direct_text(&cursor, "target"); direct_text(&cursor, "target.example");
                direct_text(&cursor, "remote");
            } else {
                CHECK(outcome[0] != 0 && result == -1 && n == 0);
                zeroed(plan, sizeof(plan));
            }
            finish_handle(token); drop(&source); drop(&request);
        }
    }

#ifdef CTOS_CONFIG_TEST_DIRECT_KEYWORD_WRAP
    /* A test-only hook bypass demonstrates the independent final Options gate. */
    const char *raw[] = {"user@none", "none:22", "ssh://none", "none,other", "other,none", "none # comment"};
    for (unsigned int profile = 0; profile < 2; profile++) {
        for (unsigned int i = 0; i < sizeof(raw) / sizeof(raw[0]); i++) {
            case_index = 20000 + profile * 100 + i;
            char body[1024]; snprintf(body, sizeof(body), "Host target\n HostName target.example\n"
                " User remote\n UserKnownHostsFile ~/.ssh/known_hosts\n ProxyJump %s\n", raw[i]);
            struct source_wire source = one(body), request = direct_request("target", "");
            ctos_ssh_config_token token = 0;
            CHECK((profile ? ctos_ssh_config_handle_reserve_profile_direct(&token)
                : ctos_ssh_config_handle_reserve_direct(&token)) == 0);
            CHECK(load(token, &source, 0, &request, NULL) == 0);
            bypass_jump_keyword = 1; bypassed_jump_keywords = 0; bypassed_jump_raw[0] = 0;
            int32_t outcome[5]; CHECK(ctos_ssh_config_handle_run(token, outcome) == 0);
            bypass_jump_keyword = 0;
            CHECK(bypassed_jump_keywords >= 1 && strcmp(bypassed_jump_raw, raw[i]) == 0);
            unsigned char plan[CTOS_SSH_CONFIG_DIRECT_BYTES]; size_t n = 123;
            int result = profile ? ctos_ssh_config_handle_profile_direct_plan(token, plan, &n)
                : ctos_ssh_config_handle_direct_plan(token, plan, &n);
            CHECK(outcome[0] == 1 && outcome[1] == CTOS_CONFIG_UNSUPPORTED && result == -1 && n == 0);
            zeroed(plan, sizeof(plan));
            finish_handle(token); drop(&source); drop(&request);
        }
    }
#endif
}

static void mfa_direct_policy(void) {
    const char *options[] = {"", "PreferredAuthentications password,keyboard-interactive,publickey",
        "PreferredAuthentications publickey,password,keyboard-interactive",
        "PreferredAuthentications keyboard-interactive,password,publickey", "PasswordAuthentication no",
        "PubkeyAuthentication no", "KbdInteractiveAuthentication no", "PreferredAuthentications password,publickey"};
    const unsigned int password[] = {1,1,1,0,0,1,0,0}, key[] = {1,0,1,0,1,0,0,0};
    for (unsigned int profile = 0; profile < 2U; profile++) for (unsigned int i = 0; i < 8U; i++) {
        char body[1024];
        snprintf(body, sizeof(body), "Host target\n HostName target.example\n User remote\n %s\n", options[i]);
        struct source_wire source = one(body), request = direct_request("target", "");
        ctos_ssh_config_token token = 0;
        CHECK((profile ? ctos_ssh_config_handle_reserve_profile_direct(&token)
            : ctos_ssh_config_handle_reserve_direct(&token)) == 0);
        CHECK(load(token, &source, 0, &request, NULL) == 0);
        int32_t outcome[5]; CHECK(ctos_ssh_config_handle_run(token, outcome) == 0 && outcome[0] == 0);
        unsigned char plan[CTOS_SSH_CONFIG_DIRECT_BYTES]; size_t length = 0;
        CHECK((profile ? ctos_ssh_config_handle_profile_direct_plan(token, plan, &length)
            : ctos_ssh_config_handle_direct_plan(token, plan, &length)) == 0);
        CHECK(value(plan + 4) == 6 && value(plan + 28) == password[i] && value(plan + 32) == key[i]);
        finish_handle(token); drop(&request); drop(&source);
    }
}

static void server_alive_direct_policy(void) {
    const char *options[] = {"", "ServerAliveInterval 1m\n ServerAliveCountMax 4",
        "ServerAliveInterval 0\n ServerAliveCountMax 0",
        "ServerAliveInterval 2147483647\n ServerAliveCountMax 2147483647",
        "ServerAliveInterval none\n ServerAliveCountMax 10",
        "ServerAliveInterval 11\n ServerAliveInterval 7\n ServerAliveCountMax 2\n ServerAliveCountMax 8"};
    const unsigned int intervals[] = {0, 60, 0, 2147483647U, 0, 11};
    const unsigned int counts[] = {3, 4, 0, 2147483647U, 10, 2};
    for (unsigned int profile = 0; profile < 2U; profile++) {
        for (unsigned int i = 0; i < sizeof(options) / sizeof(options[0]); i++) {
            char body[1024];
            snprintf(body, sizeof(body), "Host target\n HostName fixture.example\n User remote\n %s\n", options[i]);
            struct source_wire source = one(body), request = direct_request("target", "");
            ctos_ssh_config_token token = 0;
            CHECK((profile ? ctos_ssh_config_handle_reserve_profile_direct(&token)
                : ctos_ssh_config_handle_reserve_direct(&token)) == 0);
            CHECK(load(token, &source, 0, &request, NULL) == 0);
            int32_t outcome[5]; CHECK(ctos_ssh_config_handle_run(token, outcome) == 0 && outcome[0] == 0);
            unsigned char plan[CTOS_SSH_CONFIG_DIRECT_BYTES]; size_t length = 0;
            CHECK((profile ? ctos_ssh_config_handle_profile_direct_plan(token, plan, &length)
                : ctos_ssh_config_handle_direct_plan(token, plan, &length)) == 0);
            CHECK(value(plan + 4) == 6 && value(plan + 36) == intervals[i] && value(plan + 40) == counts[i]);
            finish_handle(token); drop(&request); drop(&source);
        }
        const char *invalid[] = {"ServerAliveInterval -1", "ServerAliveInterval nonsense",
            "ServerAliveInterval 2147483648", "ServerAliveCountMax -1", "ServerAliveCountMax 2147483648"};
        for (unsigned int i = 0; i < sizeof(invalid) / sizeof(invalid[0]); i++) {
            char body[1024]; snprintf(body, sizeof(body), "Host target\n %s\n", invalid[i]);
            struct source_wire source = one(body), request = direct_request("target", "");
            ctos_ssh_config_token token = 0;
            CHECK((profile ? ctos_ssh_config_handle_reserve_profile_direct(&token)
                : ctos_ssh_config_handle_reserve_direct(&token)) == 0);
            CHECK(load(token, &source, 0, &request, NULL) == 0);
            int32_t outcome[5]; CHECK(ctos_ssh_config_handle_run(token, outcome) == 0 && outcome[0] != 0);
            unsigned char plan[CTOS_SSH_CONFIG_DIRECT_BYTES]; size_t length = 99;
            CHECK((profile ? ctos_ssh_config_handle_profile_direct_plan(token, plan, &length)
                : ctos_ssh_config_handle_direct_plan(token, plan, &length)) == -1 && length == 0);
            finish_handle(token); drop(&request); drop(&source);
        }
        struct source_wire source = wire_new(3, 1024, CTOS_SSH_IO_READ_BYTES, CTOS_SSH_CONFIG_LINES);
        record(&source, CTOS_SSH_CONFIG, ".ssh/config",
            "Host other\n ServerAliveInterval 99\nHost target\n HostName fixture.example\n User remote\n"
            " ServerAliveInterval 1m\n Include child\nHost *\n ServerAliveInterval 20\n ServerAliveCountMax 7\n");
        record(&source, CTOS_SSH_CONFIG, ".ssh/child", "ServerAliveInterval 5\nServerAliveCountMax 4\n");
        record(&source, CTOS_SSH_KNOWN_HOSTS, ".ssh/known_hosts", NULL);
        struct source_wire request = direct_request("target", "");
        ctos_ssh_config_token token = 0;
        CHECK((profile ? ctos_ssh_config_handle_reserve_profile_direct(&token)
            : ctos_ssh_config_handle_reserve_direct(&token)) == 0);
        CHECK(load(token, &source, 0, &request, NULL) == 0);
        int32_t outcome[5]; CHECK(ctos_ssh_config_handle_run(token, outcome) == 0 && outcome[0] == 0);
        unsigned char plan[CTOS_SSH_CONFIG_DIRECT_BYTES]; size_t length = 0;
        CHECK((profile ? ctos_ssh_config_handle_profile_direct_plan(token, plan, &length)
            : ctos_ssh_config_handle_direct_plan(token, plan, &length)) == 0);
        CHECK(value(plan + 36) == 60 && value(plan + 40) == 4);
        finish_handle(token); drop(&request); drop(&source);
    }
}

static void authentication_order_direct_policy(void) {
    const char *options[] = {
        "",
        "PreferredAuthentications password,publickey,keyboard-interactive",
        "PreferredAuthentications keyboard-interactive,password",
        "PreferredAuthentications password,password,publickey",
        "PreferredAuthentications password,keyboard-interactive,publickey\n PasswordAuthentication no",
        "KbdInteractiveAuthentication no",
        "PubkeyAuthentication no\n PasswordAuthentication no\n KbdInteractiveAuthentication no",
        "PreferredAuthentications password\n PreferredAuthentications publickey",
        "PreferredAuthentications password,hostbased",
        "PreferredAuthentications password,"
    };
    const unsigned int expected[] = {0x010203U, 0x030102U, 0x020300U, 0x030100U,
        0x020100U, 0x010300U, 0, 0x030000U, 0, 0};
    for (unsigned int profile = 0; profile < 2U; profile++) {
        for (unsigned int i = 0; i < sizeof(options) / sizeof(options[0]); i++) {
            char body[1024];
            snprintf(body, sizeof(body), "Host target\n HostName fixture.example\n User remote\n %s\n", options[i]);
            struct source_wire source = one(body), request = direct_request("target", "");
            ctos_ssh_config_token token = 0;
            CHECK((profile ? ctos_ssh_config_handle_reserve_profile_direct(&token)
                : ctos_ssh_config_handle_reserve_direct(&token)) == 0);
            CHECK(load(token, &source, 0, &request, NULL) == 0);
            int32_t outcome[5]; CHECK(ctos_ssh_config_handle_run(token, outcome) == 0);
            unsigned char plan[CTOS_SSH_CONFIG_DIRECT_BYTES]; size_t length = 99;
            int got = profile ? ctos_ssh_config_handle_profile_direct_plan(token, plan, &length)
                : ctos_ssh_config_handle_direct_plan(token, plan, &length);
            if (i >= 8U) CHECK(outcome[0] != 0 && got != 0 && length == 0);
            else CHECK(outcome[0] == 0 && got == 0 && value(plan + 4) == 6
                && value(plan + 44) == expected[i]);
            finish_handle(token); drop(&request); drop(&source);
        }
        struct source_wire source = wire_new(3, 1024, CTOS_SSH_IO_READ_BYTES, CTOS_SSH_CONFIG_LINES);
        record(&source, CTOS_SSH_CONFIG, ".ssh/config", "Host other\n PreferredAuthentications publickey\n"
            "Host target\n User remote\n Include child\n PreferredAuthentications publickey\n"
            "Host *\n PreferredAuthentications keyboard-interactive\n");
        record(&source, CTOS_SSH_CONFIG, ".ssh/child", "PreferredAuthentications password,keyboard-interactive\n");
        record(&source, CTOS_SSH_KNOWN_HOSTS, ".ssh/known_hosts", NULL);
        struct source_wire request = direct_request("target", ""); ctos_ssh_config_token token = 0;
        CHECK((profile ? ctos_ssh_config_handle_reserve_profile_direct(&token)
            : ctos_ssh_config_handle_reserve_direct(&token)) == 0);
        CHECK(load(token, &source, 0, &request, NULL) == 0);
        int32_t outcome[5]; CHECK(ctos_ssh_config_handle_run(token, outcome) == 0 && outcome[0] == 0);
        unsigned char plan[CTOS_SSH_CONFIG_DIRECT_BYTES]; size_t length = 0;
        CHECK((profile ? ctos_ssh_config_handle_profile_direct_plan(token, plan, &length)
            : ctos_ssh_config_handle_direct_plan(token, plan, &length)) == 0);
        CHECK(value(plan + 44) == 0x030200U);
        finish_handle(token); drop(&request); drop(&source);
    }
}

static void request_tty_direct_policy(void) {
    const char *options[] = {"", "no", "false", "yes", "true", "force", "auto", "invalid"};
    const unsigned int expected[] = {0, 1, 1, 2, 2, 3, 0, 0};
    for (unsigned int profile = 0; profile < 2; profile++) {
        for (unsigned int index = 0; index < sizeof(options) / sizeof(options[0]); index++) {
            char body[1024];
            snprintf(body, sizeof(body), "Host target\n HostName fixture.example\n User remote\n%s%s%s",
                index == 0 ? "" : " RequestTTY ", options[index], index == 0 ? "" : "\n");
            struct source_wire source = one(body), request = direct_request("target", "");
            ctos_ssh_config_token token = 0;
            CHECK((profile ? ctos_ssh_config_handle_reserve_profile_direct(&token)
                : ctos_ssh_config_handle_reserve_direct(&token)) == 0);
            CHECK(load(token, &source, 0, &request, NULL) == 0);
            int32_t outcome[5]; CHECK(ctos_ssh_config_handle_run(token, outcome) == 0);
            unsigned char plan[CTOS_SSH_CONFIG_DIRECT_BYTES]; size_t length = 99;
            int got = profile ? ctos_ssh_config_handle_profile_direct_plan(token, plan, &length)
                : ctos_ssh_config_handle_direct_plan(token, plan, &length);
            if (index == 7) CHECK(outcome[0] != 0 && got != 0 && length == 0);
            else CHECK(outcome[0] == 0 && got == 0 && value(plan + 52) == expected[index]);
            finish_handle(token); drop(&request); drop(&source);
        }
        for (int first = 0; first < 2; first++) {
            struct source_wire source = wire_new(3, 1024, CTOS_SSH_IO_READ_BYTES, CTOS_SSH_CONFIG_LINES);
            record(&source, CTOS_SSH_CONFIG, ".ssh/config", first
                ? "Host ignored\n RequestTTY force\nHost target\n User remote\n RequestTTY yes\n Include child\nHost *\n RequestTTY no\n"
                : "Host ignored\n RequestTTY force\nHost target\n User remote\n Include child\n RequestTTY yes\nHost *\n RequestTTY force\n");
            record(&source, CTOS_SSH_CONFIG, ".ssh/child", "RequestTTY no\n");
            record(&source, CTOS_SSH_KNOWN_HOSTS, ".ssh/known_hosts", NULL);
            struct source_wire request = direct_request("target", ""); ctos_ssh_config_token token = 0;
            CHECK((profile ? ctos_ssh_config_handle_reserve_profile_direct(&token)
                : ctos_ssh_config_handle_reserve_direct(&token)) == 0);
            CHECK(load(token, &source, 0, &request, NULL) == 0);
            int32_t outcome[5]; CHECK(ctos_ssh_config_handle_run(token, outcome) == 0 && outcome[0] == 0);
            unsigned char plan[CTOS_SSH_CONFIG_DIRECT_BYTES]; size_t length = 0;
            CHECK((profile ? ctos_ssh_config_handle_profile_direct_plan(token, plan, &length)
                : ctos_ssh_config_handle_direct_plan(token, plan, &length)) == 0);
            CHECK(value(plan + 52) == (first ? 2U : 1U));
            finish_handle(token); drop(&request); drop(&source);
        }
    }
}

static void keyboard_direct_policy(void) {
    const char *options[] = {"", "KbdInteractiveAuthentication no", "KbdInteractiveAuthentication yes",
        "ChallengeResponseAuthentication no", "PreferredAuthentications keyboard-interactive",
        "PreferredAuthentications publickey,password", "PreferredAuthentications password,keyboard-interactive",
        "PreferredAuthentications keyboard-interactive,publickey,password", "PreferredAuthentications password,",
        "PreferredAuthentications keyboard-interactive,hostbased", "KbdInteractiveDevices pam",
        "PreferredAuthentications password\n PreferredAuthentications keyboard-interactive",
        "KbdInteractiveAuthentication no\n KbdInteractiveAuthentication yes"};
    for (unsigned int profile = 0; profile < 2; profile++) {
        for (unsigned int index = 0; index < sizeof(options) / sizeof(options[0]); index++) {
            char body[1024];
            snprintf(body, sizeof(body), "Host target\n HostName fixture.example\n User remote\n %s\n", options[index]);
            struct source_wire source = one(body), request = direct_request("target", "");
            ctos_ssh_config_token token = 0;
            CHECK((profile ? ctos_ssh_config_handle_reserve_profile_direct(&token)
                : ctos_ssh_config_handle_reserve_direct(&token)) == 0);
            CHECK(load(token, &source, 0, &request, NULL) == 0);
            int32_t outcome[5];
            CHECK(ctos_ssh_config_handle_run(token, outcome) == 0);
            unsigned char plan[CTOS_SSH_CONFIG_DIRECT_BYTES]; size_t length = 99;
            int got = profile ? ctos_ssh_config_handle_profile_direct_plan(token, plan, &length)
                : ctos_ssh_config_handle_direct_plan(token, plan, &length);
            if (index >= 8 && index <= 10) CHECK(outcome[0] != 0 && got != 0 && length == 0);
            else {
                CHECK(outcome[0] == 0 && got == 0 && value(plan + 4) == 6);
                CHECK(value(plan + 24) == (index != 1 && index != 3 && index != 5 && index != 11 && index != 12));
                CHECK(value(plan + 16) == (index != 4 && index != 6 && index != 11));
                CHECK(value(plan + 20) == (index != 4));
            }
            finish_handle(token); drop(&request); drop(&source);
        }
    }
}

static void low_memlock_child(void) {
    const struct rlimit limit = {.rlim_cur = 65536, .rlim_max = 65536};
    struct rlimit actual;
    CHECK(setrlimit(RLIMIT_MEMLOCK, &limit) == 0);
    CHECK(getrlimit(RLIMIT_MEMLOCK, &actual) == 0 && actual.rlim_cur == 65536 && actual.rlim_max == 65536);
    const char *body = "Host ctos-key\n HostName fixture.example\n User fixture\n Port 22\n"
        " IdentityFile ~/.ssh/id_rsa\n IdentitiesOnly yes\n UserKnownHostsFile ~/.ssh/known_hosts\n";
    struct source_wire w = wire_new(4, 1024, CTOS_SSH_IO_READ_BYTES, CTOS_SSH_CONFIG_LINES);
    record(&w, CTOS_SSH_CONFIG, ".ssh/ctos-manual", body);
    record(&w, CTOS_SSH_PRIVATE_KEY, ".ssh/id_rsa", NULL);
    record(&w, CTOS_SSH_PUBLIC_KEY, ".ssh/id_rsa.pub", NULL);
    record(&w, CTOS_SSH_KNOWN_HOSTS, ".ssh/known_hosts", NULL);
    CHECK(w.n < 4096);
    unsigned int before = fd_count();
    ctos_ssh_config_token token = 0;
    int32_t outcome[5];
    CHECK(ctos_ssh_config_handle_reserve_resource_audit(&token) == 0);
    CHECK(load(token, &w, 0, NULL, NULL) == 0);
    CHECK(owned_length == w.n);
    CHECK(ctos_ssh_config_handle_run(token, outcome) == 0 && outcome[0] == 0);
    const size_t result_capacity = CTOS_SSH_CONFIG_DIRECT_BYTES > CTOS_SSH_CONFIG_RESOURCE_BYTES
        ? CTOS_SSH_CONFIG_DIRECT_BYTES : CTOS_SSH_CONFIG_RESOURCE_BYTES;
    unsigned char *result = malloc(result_capacity);
    size_t length = 0;
    CHECK(result != NULL);
    CHECK(ctos_ssh_config_handle_resource_audit(token, result, &length) == 0 && length > 0);
    finish_handle(token);

    struct source_wire selected = direct_request("ctos-key", "");
    CHECK(ctos_ssh_config_handle_reserve_direct(&token) == 0);
    CHECK(load(token, &w, 0, &selected, NULL) == 0);
    CHECK(ctos_ssh_config_handle_run(token, outcome) == 0 && outcome[0] == 0);
    CHECK(ctos_ssh_config_handle_direct_plan(token, result, &length) == 0);
    CHECK(value(result + 8) == 22 && value(result + 24) == 1 && value(result + 64) == 1 && value(result + 68) == 1);
    const unsigned char *cursor = result + 88;
    direct_text(&cursor, "ctos-key"); direct_text(&cursor, "fixture.example"); direct_text(&cursor, "fixture");
    direct_text(&cursor, ".ssh/id_rsa"); direct_text(&cursor, ".ssh/known_hosts");
    CHECK((size_t)(cursor - result) == length);
    finish_handle(token); drop(&selected); drop(&w);

    // The original C constructor follows the same protected-bytes/public-table layout.
    struct ctos_ssh_config_file files[] = {
        file(CTOS_SSH_CONFIG, ".ssh/ctos-manual", body), file(CTOS_SSH_PRIVATE_KEY, ".ssh/id_rsa", NULL),
        file(CTOS_SSH_PUBLIC_KEY, ".ssh/id_rsa.pub", NULL), file(CTOS_SSH_KNOWN_HOSTS, ".ssh/known_hosts", NULL)
    };
    struct ctos_ssh_config_request requested = request(); requested.alias = "ctos-key";
    struct ctos_ssh_config_eval *evaluator = open_files(files, 4, 0, &requested);
    struct ctos_ssh_config_error error;
    struct ctos_ssh_config_summary summary;
    CHECK(run(evaluator, &error) == 0);
    CHECK(ctos_ssh_config_eval_summary(evaluator, &summary) == 0 && strcmp(summary.hostname, "fixture.example") == 0);
    finish(evaluator);

    // Real kernel quota denial must occur before JNI's trusted copy is called.
    char *large = malloc(131073); CHECK(large != NULL);
    memset(large, '#', 131072); large[131072] = 0;
    w = one(large); free(large);
    token = reserve(1);
    struct copy_context copy = {0};
    unsigned int locks = locked_regions;
    CHECK(load(token, &w, 0, NULL, &copy) == -1 && errno == ENOMEM);
    CHECK(copy.source_calls == 0 && copy.request_calls == 0 && locked_regions == locks);
    CHECK(owned_mapping != NULL); zeroed(owned_mapping, owned_length);
    CHECK(ctos_ssh_config_handle_run(token, outcome) == 0 && outcome[0] == 2 && outcome[4] == ENOMEM);
    finish_handle(token); drop(&w);
    memset(result, 0, result_capacity); free(result);
    CHECK(fd_count() == before && owned_mapping == NULL && effects == 0 && capabilities == 0);
    for (unsigned int i = 0; i < 256; i++) CHECK(managed[i].p == NULL);
    printf("SSH_CONFIG_MEMLOCK limit=65536 manual_resource=pass manual_direct=pass native_direct=pass oversized_precopy=denied cleanup=pass\n");
    fflush(stdout);
}

pid_t __real_fork(void);
static void low_memlock(void) {
    struct rlimit before, after;
    CHECK(getrlimit(RLIMIT_MEMLOCK, &before) == 0);
    // Explicit test isolation uses the real fork; parser-driven fork stays denied/observed.
    CHECK(fflush(stdout) == 0);
    pid_t child = __real_fork(); CHECK(child >= 0);
    if (child == 0) { low_memlock_child(); _exit(0); }
    int status = 0;
    CHECK(waitpid(child, &status, 0) == child && WIFEXITED(status) && WEXITSTATUS(status) == 0);
    CHECK(getrlimit(RLIMIT_MEMLOCK, &after) == 0 && before.rlim_cur == after.rlim_cur && before.rlim_max == after.rlim_max);
}

static void reservations(void) {
    ctos_ssh_config_token tokens[CTOS_SSH_CONFIG_HANDLE_SLOTS];
    for (unsigned int i = 0; i < CTOS_SSH_CONFIG_HANDLE_SLOTS; i++) {
        tokens[i] = reserve(1); if (i) CHECK(tokens[i] > tokens[i - 1]);
    }
    ctos_ssh_config_token token = 99;
    CHECK(ctos_ssh_config_handle_reserve_detached(1, &token) == -1 && errno == EBUSY && token == 0);
    for (unsigned int i = 0; i < CTOS_SSH_CONFIG_HANDLE_SLOTS; i++) finish_handle(tokens[i]);
    CHECK(ctos_ssh_config_handle_test_seed_next(INT64_MAX) == 0);
    CHECK(ctos_ssh_config_handle_reserve_detached(1, &token) == -1 && errno == EBUSY && token == 0);
}
int main(void) {
    CHECK(ctos_detached_baseline_main() == 0);
    unsigned int before = fd_count(); observe = 1;
    basic_registry(); malformed_wire(); request_modes(); budgets(); staged_declarations(); failures_and_cancel(); result_lifetime(); direct_plans(); direct_proxyjump_none_policy(); profile_plans(); profile_forwards(); profile_encoding_limit(); profile_routes(); keyboard_direct_policy(); mfa_direct_policy(); server_alive_direct_policy(); request_tty_direct_policy(); authentication_order_direct_policy(); low_memlock(); reservations();
    CHECK(fd_count() == before && capabilities == 0 && effects == 0 && owned_mapping == NULL);
    for (unsigned int i = 0; i < 256; i++) CHECK(managed[i].p == NULL);
    observe = 0;
    printf("SSH_CONFIG_MANAGED_DETACHED checks=%u effects=%u capabilities=%u baseline=included gate=pass\n", checks, effects, capabilities);
    return 0;
}
