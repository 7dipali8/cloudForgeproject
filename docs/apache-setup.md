# Apache HTTP Server (`httpd`) Setup & Verification Guide

This document details how Apache HTTP Server serves the **CLOUDFORGE** static website on RHEL 10 and lists the key commands used for manual inspection and validation.

---

## Document Root Layout

`scripts/setup-webserver.sh` deploys the frontend files into Apache's default document root `/var/www/html/`:

```text
/var/www/html/
├── index.html
├── css/
│   └── style.css
├── js/
│   └── script.js
└── assets/
    └── icons/
        ├── ami-image.svg
        ├── apache.svg
        ├── aws.svg
        ├── bash.svg
        ├── css3.svg
        ├── github.svg
        ├── html5.svg
        ├── launch-template.svg
        ├── linux.svg
        ├── redhat.svg
        ├── security.svg
        ├── server-ec2.svg
        ├── storage-ebs.svg
        └── terminal-ssh.svg
```

### Ownership & Permissions

| Target | Owner:Group | Permissions | Reason |
| --- | --- | --- | --- |
| Directories (`/var/www/html`, `css`, `js`, `assets`, `icons`) | `root:apache` | `755` (`drwxr-xr-x`) | Allows Apache (`apache` user) to traverse directories without allowing it to modify content. |
| Static files (`index.html`, `.css`, `.js`, `.svg`) | `root:apache` | `644` (`-rw-r--r--`) | World-readable / Apache-readable; writable only by `root`. |

---

## Step-by-Step Manual Apache Commands (Reference)

If configuring Apache manually for learning or interview prep:

```bash
# 1. Install Apache HTTP Server
sudo dnf install -y httpd

# 2. Verify installation
rpm -q httpd
httpd -v

# 3. Enable on boot and start immediately
sudo systemctl enable --now httpd

# 4. Validate Apache configuration syntax
sudo apachectl configtest

# 5. Copy frontend entry point and asset directories
sudo mkdir -p /var/www/html
sudo cp -a frontend/index.html /var/www/html/index.html
sudo cp -a frontend/css frontend/js frontend/assets /var/www/html/

# 6. Apply ownership, permissions, and SELinux context
sudo chown -R root:apache /var/www/html
sudo find /var/www/html -type d -exec chmod 755 {} +
sudo find /var/www/html -type f -exec chmod 644 {} +
sudo restorecon -Rv /var/www/html

# 7. Reload Apache cleanly
sudo systemctl reload httpd
```

---

## Verification Commands

Run the automated verification script:

```bash
bash scripts/verify-webserver.sh
```

Or check each component individually:

```bash
# Service status (should show active (running) and enabled)
sudo systemctl status httpd --no-pager
systemctl is-enabled httpd

# Confirm TCP port 80 is listening
sudo ss -tlnp | grep ':80'

# Confirm HTTP 200 status locally
curl -sS -o /dev/null -w "%{http_code}\n" http://127.0.0.1/

# Confirm HTML headers and content
curl -I http://127.0.0.1/
curl -fsS http://127.0.0.1/ | grep -i "CLOUDFORGE"

# Verify CSS and SVG logo serving
curl -sS -o /dev/null -w "CSS: %{http_code}\n" http://127.0.0.1/css/style.css
curl -sS -o /dev/null -w "AWS SVG: %{http_code}\n" http://127.0.0.1/assets/icons/aws.svg
```

### Browser Verification

From your local computer, open:

```text
http://<SOURCE_PUBLIC_IP>/
```

Confirm:
- Dark navy CLOUDFORGE hero loads with `"Building on the Power of Linux."`.
- Official brand SVG logos display crisply in **Infrastructure Overview** and **Technology Stack** (AWS, Red Hat, Apache feather, Linux Tux, HTML5, CSS3, GitHub, and shield icon).
- Navigation links (`Overview`, `Infrastructure`, `Technology`, `Deployment Flow`) scroll smoothly.
- Layout adapts cleanly on desktop, tablet, and mobile viewports.

*(Note: Use `http://`, not `https://`, because port 443 / TLS is not configured in this baseline single-instance setup.)*
