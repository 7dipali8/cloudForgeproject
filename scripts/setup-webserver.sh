#!/usr/bin/env bash
# ==============================================================================
# CLOUDFORGE — Automated RHEL 10 Apache HTTP Server Setup Script
# File: scripts/setup-webserver.sh
# Target OS: Red Hat Enterprise Linux 10 (AWS EC2, ap-south-1)
# Purpose: Idempotently configure Apache (httpd), deploy the CloudForge static
#          frontend to /var/www/html, safely handle firewalld if present,
#          and verify service, port 80, and HTTP response.
# Usage:   sudo bash scripts/setup-webserver.sh
# ==============================================================================

set -euo pipefail

# ------------------------------------------------------------------------------
# Configuration
# ------------------------------------------------------------------------------
readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
readonly FRONTEND_DIR="${REPO_ROOT}/frontend"
readonly DOC_ROOT="/var/www/html"
readonly HTTP_PORT="80"
readonly TEST_URL="http://127.0.0.1/"

# ------------------------------------------------------------------------------
# Logging Helpers
# ------------------------------------------------------------------------------
log_info()  { printf '[INFO]  %s\n' "$*"; }
log_ok()    { printf '[PASS]  %s\n' "$*"; }
log_warn()  { printf '[WARN]  %s\n' "$*" >&2; }
log_error() { printf '[FAIL]  %s\n' "$*" >&2; }

die() {
  log_error "$*"
  log_error "CLOUDFORGE setup aborted."
  exit 1
}

# ------------------------------------------------------------------------------
# 0. Verify Root Privileges
# ------------------------------------------------------------------------------
check_root() {
  if [[ "${EUID}" -ne 0 ]]; then
    die "This script must be run with root privileges. Use: sudo bash $0"
  fi
  log_ok "Running with root privileges."
}

# ------------------------------------------------------------------------------
# 1 & 2. Identify Operating System and Verify RHEL 10
# ------------------------------------------------------------------------------
verify_rhel10() {
  log_info "Identifying operating system..."

  if [[ ! -r /etc/os-release ]]; then
    die "/etc/os-release not found. Unable to identify operating system."
  fi

  # shellcheck source=/dev/null
  source /etc/os-release

  local os_id="${ID:-unknown}"
  local os_version="${VERSION_ID:-unknown}"
  local os_pretty="${PRETTY_NAME:-${os_id} ${os_version}}"

  log_info "Detected OS: ${os_pretty} (ID=${os_id}, VERSION_ID=${os_version})"

  if [[ -r /etc/redhat-release ]]; then
    log_info "Release file: $(cat /etc/redhat-release)"
  fi

  if [[ "${os_id}" != "rhel" ]]; then
    die "Unsupported OS '${os_id}'. This script requires Red Hat Enterprise Linux 10 (ID=rhel)."
  fi

  if [[ "${os_version}" != 10* ]]; then
    die "Unsupported RHEL version '${os_version}'. This script requires RHEL 10."
  fi

  log_ok "Verified Red Hat Enterprise Linux 10 (${os_version})."
}

# ------------------------------------------------------------------------------
# 3 & 4. Check Repository Availability and Update Packages
# ------------------------------------------------------------------------------
check_repos_and_update() {
  command -v dnf >/dev/null 2>&1 || die "'dnf' package manager not found."

  log_info "Checking enabled DNF repositories..."
  local repolist_output
  if ! repolist_output="$(dnf repolist --enabled 2>&1)"; then
    log_error "${repolist_output}"
    die "Failed to query enabled DNF repositories. Check RHUI/subscription-manager connectivity."
  fi

  printf '%s\n' "${repolist_output}"

  if ! printf '%s\n' "${repolist_output}" | grep -qiE 'appstream|baseos|rhui'; then
    log_warn "Standard BaseOS/AppStream/RHUI repo names were not detected; attempting metadata refresh anyway."
  fi

  log_info "Refreshing repository metadata..."
  dnf makecache --refresh >/dev/null

  log_info "Updating installed system packages (this may take a few minutes)..."
  dnf upgrade -y

  log_ok "Repositories verified and system packages updated."
}

# ------------------------------------------------------------------------------
# 5. Install Apache HTTP Server (httpd)
# ------------------------------------------------------------------------------
install_apache() {
  log_info "Checking whether Apache HTTP Server (httpd) is installed..."

  if rpm -q httpd >/dev/null 2>&1; then
    log_ok "Apache already installed: $(rpm -q httpd)"
  else
    log_info "Installing Apache HTTP Server via dnf..."
    dnf install -y httpd
    rpm -q httpd >/dev/null 2>&1 || die "httpd package failed to install."
    log_ok "Installed Apache: $(rpm -q httpd)"
  fi
}

# ------------------------------------------------------------------------------
# 6. Enable and Start httpd Service
# ------------------------------------------------------------------------------
start_and_enable_apache() {
  log_info "Enabling and starting httpd service..."
  systemctl enable --now httpd

  if ! systemctl is-enabled --quiet httpd; then
    die "httpd is not enabled to start on boot."
  fi

  if ! systemctl is-active --quiet httpd; then
    systemctl status httpd --no-pager >&2 || true
    die "httpd service failed to start."
  fi

  log_ok "httpd is enabled and running."
}

# ------------------------------------------------------------------------------
# Optional Local Firewall (firewalld) Configuration
# Note: AWS Security Groups act as a stateful VIRTUAL firewall outside the OS,
#       controlling inbound/outbound traffic at the EC2 network interface (ENI).
#       Linux firewalld is a HOST-BASED firewall running inside RHEL itself.
#       Both must allow TCP 80 for HTTP if firewalld is installed and active.
#       SSH (TCP 22) is explicitly preserved so remote access is never locked out.
# ------------------------------------------------------------------------------
configure_firewall_if_present() {
  log_info "Checking for firewalld host firewall..."

  if ! command -v firewall-cmd >/dev/null 2>&1 || ! rpm -q firewalld >/dev/null 2>&1; then
    log_info "firewalld is not installed on this instance. Skipping firewall-cmd configuration."
    log_info "Ensure your AWS EC2 Security Group allows TCP 22 (My IP) and TCP 80 (HTTP)."
    return 0
  fi

  if ! systemctl is-active --quiet firewalld; then
    log_info "firewalld is installed but not running. Skipping firewall-cmd rules."
    return 0
  fi

  log_info "firewalld is active. Ensuring SSH (TCP 22) stays allowed before adding HTTP (TCP 80)..."
  if ! firewall-cmd --query-service=ssh >/dev/null 2>&1; then
    firewall-cmd --permanent --add-service=ssh >/dev/null
    log_ok "Added permanent 'ssh' service rule to firewalld to protect SSH access."
  else
    log_ok "firewalld already allows 'ssh'."
  fi

  if ! firewall-cmd --query-service=http >/dev/null 2>&1; then
    firewall-cmd --permanent --add-service=http >/dev/null
    firewall-cmd --reload >/dev/null
    log_ok "Added permanent 'http' (TCP 80) service rule and reloaded firewalld."
  else
    log_ok "firewalld already allows 'http' (TCP 80)."
  fi
}

# ------------------------------------------------------------------------------
# 7, 8 & 9. Prepare Document Root, Deploy Frontend, Set Ownership & Permissions
# ------------------------------------------------------------------------------
deploy_frontend() {
  log_info "Validating frontend source directory: ${FRONTEND_DIR}"

  if [[ ! -f "${FRONTEND_DIR}/index.html" ]]; then
    die "Frontend entry point not found at '${FRONTEND_DIR}/index.html'."
  fi

  # Create Apache document root if missing
  if [[ ! -d "${DOC_ROOT}" ]]; then
    log_info "Creating Apache document root: ${DOC_ROOT}"
    mkdir -p "${DOC_ROOT}"
  fi

  log_info "Deploying CloudForge frontend files to ${DOC_ROOT}..."
  # Remove only old CloudForge asset folders before syncing so reruns stay clean
  rm -rf "${DOC_ROOT}/css" "${DOC_ROOT}/js" "${DOC_ROOT}/assets"

  cp -a "${FRONTEND_DIR}/index.html" "${DOC_ROOT}/index.html"

  for subdir in css js assets; do
    if [[ -d "${FRONTEND_DIR}/${subdir}" ]]; then
      cp -a "${FRONTEND_DIR}/${subdir}" "${DOC_ROOT}/${subdir}"
    fi
  done

  # Set secure, standard Apache permissions:
  # root owns web content so httpd cannot modify files; apache group reads them.
  log_info "Applying ownership and permissions on ${DOC_ROOT}..."
  chown -R root:apache "${DOC_ROOT}"
  find "${DOC_ROOT}" -type d -exec chmod 755 {} +
  find "${DOC_ROOT}" -type f -exec chmod 644 {} +

  # Restore SELinux file context for httpd content if SELinux tooling is available
  if command -v restorecon >/dev/null 2>&1; then
    log_info "Restoring SELinux contexts on ${DOC_ROOT}..."
    restorecon -Rv "${DOC_ROOT}" >/dev/null
    log_ok "SELinux contexts restored."
  else
    log_warn "restorecon not found; skipping SELinux context restoration."
  fi

  # Validate Apache configuration syntax and reload gracefully
  if command -v apachectl >/dev/null 2>&1; then
    apachectl configtest >/dev/null 2>&1 || {
      apachectl configtest >&2 || true
      die "Apache configuration syntax check failed."
    }
  fi

  systemctl reload httpd || systemctl restart httpd
  log_ok "Frontend deployed and Apache reloaded."
}

# ------------------------------------------------------------------------------
# 10, 11 & 12. Verify Apache Service, Port 80, and HTTP Response via curl
# ------------------------------------------------------------------------------
verify_deployment() {
  log_info "Verifying Apache service status..."
  if systemctl is-active --quiet httpd; then
    log_ok "httpd service is active (running)."
  else
    die "httpd service is not active after deployment."
  fi

  log_info "Verifying TCP port ${HTTP_PORT} is listening..."
  command -v ss >/dev/null 2>&1 || die "'ss' utility not found (install iproute package)."
  local listen_output
  listen_output="$(ss -tlnp 2>/dev/null | grep -E ":${HTTP_PORT}[[:space:]]" || true)"
  if [[ -z "${listen_output}" ]]; then
    die "Nothing is listening on TCP port ${HTTP_PORT}."
  fi
  printf '%s\n' "${listen_output}"
  log_ok "TCP port ${HTTP_PORT} is listening."

  log_info "Testing local HTTP response with curl (${TEST_URL})..."
  command -v curl >/dev/null 2>&1 || die "'curl' utility not found."
  local http_code
  http_code="$(curl -sS -o /dev/null -w "%{http_code}" "${TEST_URL}")"
  if [[ "${http_code}" != "200" ]]; then
    die "Expected HTTP 200 from ${TEST_URL}, got HTTP ${http_code}."
  fi

  if curl -fsS "${TEST_URL}" | grep -q "CLOUDFORGE"; then
    log_ok "HTTP 200 received and CLOUDFORGE content confirmed."
  else
    die "HTTP 200 received, but expected CLOUDFORGE marker was missing from page body."
  fi
}

# ------------------------------------------------------------------------------
# Main Execution Flow
# ------------------------------------------------------------------------------
main() {
  printf '\n=========================================================\n'
  printf '  CLOUDFORGE — RHEL 10 Apache Web Server Setup\n'
  printf '=========================================================\n\n'

  check_root
  verify_rhel10
  check_repos_and_update
  install_apache
  start_and_enable_apache
  configure_firewall_if_present
  deploy_frontend
  verify_deployment

  printf '\n=========================================================\n'
  printf '  [SUCCESS] CLOUDFORGE web server setup completed.\n'
  printf '  Document Root : %s\n' "${DOC_ROOT}"
  printf '  Local Test    : %s (HTTP 200 OK)\n' "${TEST_URL}"
  printf '  Next Step     : Run scripts/verify-webserver.sh and\n'
  printf '                  test via EC2 public IPv4 in browser.\n'
  printf '=========================================================\n\n'
}

main "$@"
