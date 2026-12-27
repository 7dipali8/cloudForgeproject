# RHEL 10 Configuration & Automation Guide

This document explains how **Red Hat Enterprise Linux 10** is validated, updated, secured, and prepared for Apache HTTP Server using `scripts/setup-webserver.sh`.

---

## AWS Security Groups vs. Linux `firewalld`

Understanding both firewall layers prevents accidental lockouts and confusing connectivity issues:

| Aspect | AWS Security Group | Linux `firewalld` |
| --- | --- | --- |
| Location | Outside the EC2 OS (at the virtual NIC / ENI level) | Inside the RHEL 10 operating system |
| Statefulness | Stateful (return traffic automatically allowed) | Stateful (powered by `nftables` on RHEL 10) |
| Default on AWS RHEL AMIs | Mandatory; blocks all inbound traffic unless explicitly allowed | May **not** be installed or enabled by default in minimal cloud images |
| Managed via | AWS Console / AWS CLI / IaC | `firewall-cmd` & `systemctl` inside Linux |
| Risk of SSH lockout | Updating TCP 22 rule incorrectly drops new SSH connections | Enabling `firewalld` without allowing `ssh` blocks port 22 inside the OS |

**CLOUDFORGE Design Rule:** `scripts/setup-webserver.sh` **never assumes `firewalld` is installed**. It checks both `command -v firewall-cmd` and `rpm -q firewalld`, confirms whether the service is active, explicitly verifies `ssh` is permitted before modifying anything, and only then adds `http` (TCP 80).

---

## What `scripts/setup-webserver.sh` Automates

| Step | Command / Tool Used | Purpose |
| --- | --- | --- |
| 0. Root check | `${EUID}` | Ensures administrative privileges before modifying packages or `/var/www/html`. |
| 1–2. OS check | `/etc/os-release`, `/etc/redhat-release` | Confirms `ID=rhel` and `VERSION_ID` starts with `10`. |
| 3–4. Repos & updates | `dnf repolist --enabled`, `dnf makecache`, `dnf upgrade -y` | Confirms RHUI/BaseOS/AppStream repositories work and updates system packages. |
| 5. Apache install | `rpm -q httpd`, `dnf install -y httpd` | Installs Apache only if missing (idempotent). |
| 6. Service enable | `systemctl enable --now httpd` | Starts Apache immediately and persists across reboots (critical for Custom AMI clones). |
| Optional firewall | `firewall-cmd` (only if installed & active) | Protects `ssh`, enables `http`, reloads rules safely. |
| 7–9. Deploy site | `mkdir`, `cp -a`, `chown`, `chmod`, `restorecon` | Copies `index.html`, `css/`, `js/`, and `assets/` to `/var/www/html` with secure ownership (`root:apache`), permissions (`755`/`644`), and SELinux labels. |
| 10–12. Verify | `systemctl is-active`, `ss -tlnp`, `curl` | Confirms `httpd` runs, TCP 80 listens, and `http://127.0.0.1/` returns HTTP `200` with `CLOUDFORGE` content. |

---

## Running the Script (Linux SSH Session)

```bash
# Move into the copied repository directory
cd ~/CloudForge-AWS-RHEL10-WebServer

# Normalize line endings if copied from Windows (optional safety check)
sed -i 's/\r$//' scripts/*.sh

# Make scripts executable
chmod +x scripts/setup-webserver.sh scripts/verify-webserver.sh

# Run the automated setup script
sudo bash scripts/setup-webserver.sh
```

The script is **safe to rerun (idempotent)**: rerunning it will skip already-installed packages, preserve SSH access, cleanly refresh the deployed frontend assets in `/var/www/html`, re-apply permissions and SELinux contexts, reload Apache, and re-verify HTTP `200`.

---

## Manual Inspection Commands (Linux)

```bash
# Check OS version
cat /etc/redhat-release

# Check enabled repositories
sudo dnf repolist --enabled

# Check Apache RPM package
rpm -q httpd

# Check whether firewalld exists (non-destructive)
rpm -q firewalld || echo "firewalld not installed"

# Check SELinux enforcing mode
getenforce
```

## SELinux Considerations on RHEL 10

RHEL 10 runs SELinux in **Enforcing** mode by default. Do **not** disable SELinux to solve permission errors. Instead, maintain proper file contexts:

```bash
# Inspect current contexts inside /var/www/html
ls -laZ /var/www/html

# Expected context type for static web files:
#   system_u:object_r:httpd_sys_content_t:s0

# Restore default policy contexts if files were moved instead of copied
sudo restorecon -Rv /var/www/html
```
