# Troubleshooting Guide

Use this runbook to diagnose and resolve common AWS EC2, SSH, RHEL 10, Apache, SELinux, and firewall issues encountered during the **CLOUDFORGE** deployment.

---

## 1. SSH Connection Failures

| Symptom | Likely Cause | Fix |
| --- | --- | --- |
| `Connection timed out` on port 22 | Security Group blocks your current IP, or subnet lacks Internet Gateway route | Update SG inbound TCP 22 to your current public IP (`My IP`). Confirm route table has `0.0.0.0/0 -> igw-...` and instance has a public IPv4 address. |
| `Permission denied (publickey)` | Wrong username or wrong `.pem` key | Official AWS RHEL 10 AMIs use **`ec2-user`** (not `root`, `ubuntu`, or `admin`). Confirm key matches the EC2 key pair chosen at launch. |
| `UNPROTECTED PRIVATE KEY FILE` (Windows PowerShell) | Overly broad NTFS permissions on `.pem` | Run `icacls $keyPath /inheritance:r` and `icacls $keyPath /grant:r "$($env:USERNAME):(R)"`. |
| `Connection refused` | `sshd` not running or booting | Wait 1–2 minutes for EC2 status checks to pass; inspect **EC2 → System Log / Instance Screenshot**. |

---

## 2. Apache (`httpd`) Not Starting

Check the service status and recent journal logs:

```bash
sudo systemctl status httpd --no-pager -l
sudo journalctl -u httpd -n 50 --no-pager
sudo apachectl configtest
```

Common causes:
- **Syntax error in `/etc/httpd/conf/`**: Fix the line reported by `apachectl configtest`, then run `sudo systemctl restart httpd`.
- **Port 80 already in use**: Check `sudo ss -tlnp | grep ':80'` to identify any conflicting process.
- **Bad ownership or missing log dir**: Confirm `/var/log/httpd` exists and is writable by `root`.

---

## 3. HTTP `403 Forbidden`

Likely causes:
1. **Incorrect file permissions** on `/var/www/html` or subdirectories.
2. **SELinux context mismatch** (very common if files were `mv`'d from `/home/ec2-user` instead of copied cleanly).
3. **Missing `index.html`** causing directory listing to be blocked.

Fixes:

```bash
# Check Apache error log for exact denial reason
sudo tail -n 30 /var/log/httpd/error_log

# Check SELinux labels
ls -laZ /var/www/html

# Re-apply standard ownership, permissions, and SELinux context
sudo chown -R root:apache /var/www/html
sudo find /var/www/html -type d -exec chmod 755 {} +
sudo find /var/www/html -type f -exec chmod 644 {} +
sudo restorecon -Rv /var/www/html
sudo systemctl reload httpd
```

If SELinux is still blocking access, inspect recent denials:

```bash
sudo ausearch -m avc -ts recent 2>/dev/null || sudo journalctl -t setroubleshoot -n 20
```

---

## 4. HTTP `404 Not Found`

- Confirm the entry point exists at `/var/www/html/index.html` (exact lowercase filename).
- Confirm asset directories were copied, not just `index.html`:

```bash
ls -la /var/www/html
ls -la /var/www/html/css /var/www/html/js /var/www/html/assets/icons
```

- Re-run `sudo bash scripts/setup-webserver.sh` to redeploy all frontend assets cleanly.

---

## 5. Port 80 Not Accessible from Browser (Works Locally via `curl`)

If `curl http://127.0.0.1/` returns `200`, but `http://<PUBLIC_IP>/` times out:

1. **AWS Security Group**: Verify inbound rule `HTTP | TCP | 80 | 0.0.0.0/0` (or your testing IP CIDR) is attached to **that specific EC2 instance**.
2. **Browser Protocol**: Confirm you opened **`http://`**, NOT `https://` (port 443 is not configured).
3. **Local `firewalld`**: Check if `firewalld` is running and blocking `http`:
   ```bash
   if command -v firewall-cmd >/dev/null 2>&1 && systemctl is-active --quiet firewalld; then
     sudo firewall-cmd --list-services
     sudo firewall-cmd --permanent --add-service=http
     sudo firewall-cmd --reload
   fi
   ```
4. **Network ACL (NACL)**: Default AWS VPC NACLs allow all traffic; if using a custom NACL, verify inbound TCP 80 and outbound ephemeral ports (`1024-65535`) are allowed.

---

## 6. `firewalld` Not Installed

Some minimal cloud RHEL images omit `firewalld` to reduce image footprint. This is **normal** and **not an error** — `scripts/setup-webserver.sh` and `scripts/verify-webserver.sh` detect this automatically and skip `firewall-cmd` commands. Rely on AWS Security Groups for perimeter filtering.

---

## 7. Missing Frontend Files / Broken Logos

- Verify SVG files exist in `/var/www/html/assets/icons/` and return HTTP `200`:
  ```bash
  for icon in aws.svg redhat.svg apache.svg linux.svg html5.svg css3.svg github.svg security.svg; do
    code=$(curl -sS -o /dev/null -w "%{http_code}" "http://127.0.0.1/assets/icons/${icon}")
    printf "%-15s HTTP %s\n" "$icon" "$code"
  done
  ```
- Confirm `style.css` and `script.js` are served correctly and check browser DevTools Console/Network tab for any failed paths.
- If `setup-webserver.sh` reports missing `frontend/index.html`, confirm you copied the entire `CloudForge-AWS-RHEL10-WebServer` folder (not just `scripts/`).

---

## 8. Repository or `dnf` Package Installation Failures

Symptoms: `Errors during downloading metadata for repository`, `Cannot find a valid baseurl`, or RHUI errors.

Checks:

```bash
# Confirm enabled repositories
sudo dnf repolist --enabled

# Confirm outbound DNS and HTTPS connectivity
curl -I https://aws.amazon.com --max-time 5

# Clean DNF cache and rebuild metadata
sudo dnf clean all
sudo dnf makecache --refresh
```

Common causes:
- Outbound rule removed from the Security Group (must allow outbound TCP 443 to reach AWS RHUI).
- Instance launched in a private subnet without a NAT Gateway.
- Clock skew or temporary AWS RHUI mirror hiccup (retry after 1–2 minutes).
- Windows CRLF line endings inside `.sh` scripts causing `\r: command not found`: fix with `sed -i 's/\r$//' scripts/*.sh`.
