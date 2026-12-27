#!/usr/bin/env bash
# ==============================================================================
# CLOUDFORGE — Web Server Verification Script
# File: scripts/verify-webserver.sh
# Purpose: Validate OS version, Apache installation & status, port 80 socket,
#          firewalld/SELinux state, deployed frontend files, and HTTP response.
# Usage:   bash scripts/verify-webserver.sh   (sudo optional; adds ss process info)
# ==============================================================================

set -u

# ------------------------------------------------------------------------------
# Configuration
# ------------------------------------------------------------------------------
readonly DOC_ROOT="/var/www/html"
readonly HTTP_PORT="80"
readonly TEST_URL="http://127.0.0.1/"

PASS_COUNT=0
WARN_COUNT=0
FAIL_COUNT=0

# ------------------------------------------------------------------------------
# Reporting Helpers
# ------------------------------------------------------------------------------
pass() { PASS_COUNT=$((PASS_COUNT + 1)); printf '[PASS]  %s\n' "$*"; }
warn() { WARN_COUNT=$((WARN_COUNT + 1)); printf '[WARN]  %s\n' "$*"; }
fail() { FAIL_COUNT=$((FAIL_COUNT + 1)); printf '[FAIL]  %s\n' "$*"; }
info() { printf '[INFO]  %s\n' "$*"; }

# ------------------------------------------------------------------------------
# Checks
# ------------------------------------------------------------------------------
check_os() {
  info "--- 1. Operating System ---"
  if [[ -r /etc/os-release ]]; then
    # shellcheck source=/dev/null
    source /etc/os-release
    local os_id="${ID:-unknown}"
    local os_ver="${VERSION_ID:-unknown}"
    local os_pretty="${PRETTY_NAME:-unknown}"

    info "Detected: ${os_pretty}"
    if [[ "${os_id}" == "rhel" && "${os_ver}" == 10* ]]; then
      pass "RHEL 10 verified (${os_ver})."
    else
      warn "Expected RHEL 10, found ID='${os_id}', VERSION_ID='${os_ver}'."
    fi
  else
    fail "/etc/os-release not readable."
  fi
}

check_apache_install() {
  info "--- 2. Apache Installation ---"
  if command -v rpm >/dev/null 2>&1 && rpm -q httpd >/dev/null 2>&1; then
    pass "Apache package installed: $(rpm -q httpd)"
  else
    fail "Apache package (httpd) is not installed."
  fi

  if command -v httpd >/dev/null 2>&1; then
    info "Apache version: $(httpd -v | head -n 1)"
  fi
}

check_apache_service() {
  info "--- 3. Apache Service Status ---"
  if ! command -v systemctl >/dev/null 2>&1; then
    fail "systemctl command not available."
    return
  fi

  if systemctl is-active --quiet httpd; then
    pass "httpd service is active (running)."
  else
    fail "httpd service is NOT active."
  fi

  if systemctl is-enabled --quiet httpd; then
    pass "httpd service is enabled on boot."
  else
    warn "httpd service is NOT enabled on boot."
  fi
}

check_port_80() {
  info "--- 4. Listening Port ${HTTP_PORT} ---"
  if ! command -v ss >/dev/null 2>&1; then
    fail "'ss' command not available."
    return
  fi

  local sockets
  sockets="$(ss -tlnp 2>/dev/null || ss -tln 2>/dev/null || true)"
  if printf '%s\n' "${sockets}" | grep -qE ":${HTTP_PORT}[[:space:]]"; then
    pass "TCP port ${HTTP_PORT} is listening."
    printf '%s\n' "${sockets}" | grep -E "State|:${HTTP_PORT}[[:space:]]" | sed 's/^/        /'
  else
    fail "TCP port ${HTTP_PORT} is NOT listening."
  fi
}

check_firewall_and_selinux() {
  info "--- 5. Firewall & SELinux ---"
  if command -v firewall-cmd >/dev/null 2>&1 && command -v systemctl >/dev/null 2>&1 && systemctl is-active --quiet firewalld; then
    if firewall-cmd --query-service=http >/dev/null 2>&1; then
      pass "firewalld is active and allows 'http'."
    else
      fail "firewalld is active but does NOT allow 'http' service."
    fi
  else
    info "firewalld is not installed or not active (verify AWS Security Group allows TCP 80)."
  fi

  if command -v getenforce >/dev/null 2>&1; then
    local mode
    mode="$(getenforce)"
    info "SELinux mode: ${mode}"
    if [[ "${mode}" == "Enforcing" || "${mode}" == "Permissive" ]]; then
      pass "SELinux reported mode: ${mode}"
    fi
  else
    info "getenforce not available."
  fi
}

check_frontend_files() {
  info "--- 6. Website Files (${DOC_ROOT}) ---"
  local required_files=(
    "${DOC_ROOT}/index.html"
    "${DOC_ROOT}/css/style.css"
    "${DOC_ROOT}/js/script.js"
    "${DOC_ROOT}/assets/icons/aws.svg"
    "${DOC_ROOT}/assets/icons/redhat.svg"
    "${DOC_ROOT}/assets/icons/apache.svg"
    "${DOC_ROOT}/assets/icons/linux.svg"
    "${DOC_ROOT}/assets/icons/html5.svg"
    "${DOC_ROOT}/assets/icons/css3.svg"
    "${DOC_ROOT}/assets/icons/github.svg"
    "${DOC_ROOT}/assets/icons/security.svg"
  )

  local missing=0
  for file_path in "${required_files[@]}"; do
    if [[ -f "${file_path}" && -r "${file_path}" ]]; then
      pass "Present and readable: ${file_path}"
    else
      fail "Missing or unreadable: ${file_path}"
      missing=$((missing + 1))
    fi
  done

  if [[ "${missing}" -eq 0 ]]; then
    info "All required frontend files and SVG brand logos are in place."
  fi
}

check_http_response() {
  info "--- 7. Local HTTP Response ---"
  if ! command -v curl >/dev/null 2>&1; then
    fail "'curl' command not available."
    return
  fi

  local http_code
  http_code="$(curl -sS -o /dev/null -w "%{http_code}" "${TEST_URL}" || echo "000")"
  info "HTTP status code from ${TEST_URL}: ${http_code}"

  if [[ "${http_code}" == "200" ]]; then
    pass "Local HTTP response returned status code 200 OK."
  else
    fail "Expected HTTP 200 from ${TEST_URL}, received ${http_code}."
    return
  fi

  local body
  body="$(curl -fsS "${TEST_URL}" || true)"
  if printf '%s' "${body}" | grep -q "Building on the" && printf '%s' "${body}" | grep -q "CLOUDFORGE"; then
    pass "Response body contains expected CLOUDFORGE website content."
  else
    fail "Response body does not match expected CLOUDFORGE HTML content."
  fi

  local css_code
  css_code="$(curl -sS -o /dev/null -w "%{http_code}" "${TEST_URL}css/style.css" || echo "000")"
  if [[ "${css_code}" == "200" ]]; then
    pass "Stylesheet reachable (css/style.css -> HTTP ${css_code})."
  else
    fail "Stylesheet check failed (css/style.css -> HTTP ${css_code})."
  fi
}

# ------------------------------------------------------------------------------
# Main Execution Flow
# ------------------------------------------------------------------------------
main() {
  printf '\n=========================================================\n'
  printf '  CLOUDFORGE — Web Server Verification Report\n'
  printf '=========================================================\n\n'

  check_os
  check_apache_install
  check_apache_service
  check_port_80
  check_firewall_and_selinux
  check_frontend_files
  check_http_response

  printf '\n=========================================================\n'
  printf '  Summary: %d PASS | %d WARN | %d FAIL\n' "${PASS_COUNT}" "${WARN_COUNT}" "${FAIL_COUNT}"
  printf '=========================================================\n\n'

  if [[ "${FAIL_COUNT}" -gt 0 ]]; then
    printf 'Result: Verification FAILED. Review [FAIL] items above and docs/troubleshooting.md.\n\n' >&2
    exit 1
  fi

  printf 'Result: Verification PASSED. Web server is healthy and serving CLOUDFORGE.\n\n'
}

main "$@"
