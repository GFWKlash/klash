/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

/*
 * The whole C ABI of the embedded mihomo core (clash/api.go).
 *
 * klashCall takes a JSON request {"method": "...", "params": {...}} and
 * returns a JSON response {"ok": true, "result": ...} or
 * {"ok": false, "error": "..."}, allocated with malloc. Release it with
 * klashFree. Thread-safe.
 *
 * Kept by hand instead of including cgo's generated header so callers do
 * not depend on per-platform generated files.
 */

#ifndef KLASH_CORE_H
#define KLASH_CORE_H

#ifdef __cplusplus
extern "C" {
#endif

char *klashCall(char *request);
void klashFree(char *response);

#ifdef __cplusplus
}
#endif

#endif
