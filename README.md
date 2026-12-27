# CLOUDFORGE — AWS RHEL 10 Web Server & Infrastructure Automation

![AWS](https://img.shields.io/badge/AWS-EC2%20%7C%20EBS%20%7C%20AMI-232F3E?logo=amazonwebservices&logoColor=FF9900)
![Region](https://img.shields.io/badge/Region-ap--south--1%20(Mumbai)-FF9900)
![RHEL 10](https://img.shields.io/badge/OS-RHEL%2010-EE0000?logo=redhat&logoColor=white)
![Apache](https://img.shields.io/badge/Web%20Server-Apache%20httpd-D22128?logo=apache&logoColor=white)
![Bash](https://img.shields.io/badge/Automation-Bash-4EAA25?logo=gnubash&logoColor=white)
![Frontend](https://img.shields.io/badge/Frontend-HTML5%20%7C%20CSS3-E34F26?logo=html5&logoColor=white)
![License](https://img.shields.io/badge/License-MIT-blue.svg)

**CLOUDFORGE** is a portfolio-ready AWS Cloud Infrastructure & Linux Administration project that deploys a custom web server on **Red Hat Enterprise Linux 10 (RHEL 10)** using **Apache HTTP Server (`httpd`)**, automates server setup and verification in Bash, captures a reusable **EBS Snapshot** and **Custom AMI**, and provisions a second identical EC2 instance via an **EC2 Launch Template** — zero manual reinstallation required.

---

## Project Objectives

- Deploy an official **Red Hat Enterprise Linux 10** EC2 instance in **AWS Region `ap-south-1` (Mumbai)**.
- Secure network access with **EC2 Security Groups** restricting SSH (TCP 22) to administrator IP (`My IP`) and permitting HTTP (TCP 80).
- Automate Apache installation, frontend deployment, SELinux context restoration, optional `firewalld` handling, and validation via idempotent Bash scripts.
- Host a responsive **CLOUDFORGE** frontend featuring authentic official brand SVG logos (no emoji icons or fabricated live metrics).
- Create a point-in-time **EBS Root Volume Snapshot** (`RHEL10-CloudForge-Snapshot`).
- Build a reusable **Custom AMI** (`RHEL10-CloudForge-Custom-AMI`) using the EC2 Create Image workflow.
- Configure an **EC2 Launch Template** (`RHEL10-CloudForge-Template`) and launch **`RHEL10-CloudForge-WebServer-02`**, proving identical web delivery without manual setup.

---

## Architecture Diagram

```mermaid
flowchart TD
    Admin["Developer / Administrator"]
    Viewer["Website Visitors / Browser"]

    subgraph AWS["AWS Region: ap-south-1 (Mumbai)"]
        SG["AWS Security Group<br/>SSH: TCP 22 (My IP)<br/>HTTP: TCP 80"]
        EC2_01["Source EC2 Instance<br/>RHEL 10"]
        HTTPD["Apache HTTP Server (httpd)<br/>+ CloudForge Website (/var/www/html)"]
        SNAP["EBS Root Volume Snapshot<br/>RHEL10-CloudForge-Snapshot"]
        AMI["Custom AMI<br/>RHEL10-CloudForge-Custom-AMI"]
        LT["EC2 Launch Template<br/>RHEL10-CloudForge-Template"]
        EC2_02["Second EC2 Instance<br/>RHEL10-CloudForge-WebServer-02<br/>RHEL 10 + Apache + CloudForge"]
    end

    Admin -->|"SSH (TCP 22)"| SG
    Viewer -->|"HTTP (TCP 80)"| SG
    SG --> EC2_01
    EC2_01 --> HTTPD
    EC2_01 --> SNAP
    EC2_01 --> AMI
    SNAP -.->|"Backing Volume"| AMI
    AMI --> LT
    LT --> EC2_02
    SG --> EC2_02
```

For full architectural details, see [architecture/architecture.md](architecture/architecture.md) and [architecture/deployment-flow.md](architecture/deployment-flow.md).

---

## Technology Stack

| Category | Technologies |
| --- | --- |
| Cloud Platform | AWS EC2, Amazon EBS, EBS Snapshots, Custom AMIs, EC2 Launch Templates, Security Groups |
| Operating System | Red Hat Enterprise Linux 10 (RHEL 10), SELinux, `dnf`, `systemctl`, `rpm`, `ss` |
| Web Server | Apache HTTP Server (`httpd`) |
| Automation | GNU Bash (`setup-webserver.sh`, `verify-webserver.sh`) |
| Frontend | HTML5, CSS3, Vanilla JavaScript, Official Brand SVG Icons |
| Remote Access & VCS | SSH (Key Pair), Windows PowerShell OpenSSH, Git & GitHub |

---

## Repository Structure

```text
CloudForge-AWS-RHEL10-WebServer/
├── README.md
├── LICENSE
├── .gitignore
├── architecture/
│   ├── architecture.md
│   └── deployment-flow.md
├── frontend/
│   ├── index.html
│   ├── css/
│   │   └── style.css
│   ├── js/
│   │   └── script.js
│   └── assets/
│       └── icons/              # Official brand SVGs & Lucide icons
├── scripts/
│   ├── setup-webserver.sh      # Idempotent RHEL 10 + Apache deployment script
│   └── verify-webserver.sh     # End-to-end health verification script
└── docs/
    ├── aws-ec2-deployment.md
    ├── rhel10-configuration.md
    ├── apache-setup.md
    ├── ebs-snapshot.md
    ├── custom-ami.md
    ├── launch-template.md
    ├── troubleshooting.md
    └── cleanup.md
```

---

## AWS Infrastructure Details (Target Specification)

| Resource | Configured Name / Value |
| --- | --- |
| AWS Region | `ap-south-1` (Mumbai) |
| Source EC2 Instance | `RHEL10-CloudForge-WebServer-01` (Official RHEL 10 AMI) |
| Security Group | `cloudforge-rhel10-web-sg` (TCP 22 from My IP, TCP 80 for HTTP) |
| EBS Snapshot | `RHEL10-CloudForge-Snapshot` |
| Custom AMI | `RHEL10-CloudForge-Custom-AMI` |
| EC2 Launch Template | `RHEL10-CloudForge-Template` |
| Second EC2 Instance | `RHEL10-CloudForge-WebServer-02` |
| Document Root | `/var/www/html` |

> **Note:** No AWS resources are claimed as pre-deployed by this repository. Follow the steps below to provision and verify them in your own AWS account.

---

## Deployment Steps

1. **Launch Source EC2 Instance (AWS Console or CLI)**
   Follow [docs/aws-ec2-deployment.md](docs/aws-ec2-deployment.md) to launch a RHEL 10 instance in `ap-south-1` with a key pair and Security Group.
2. **Copy Project to EC2 (Windows PowerShell)**
   ```powershell
   scp -i "$env:USERPROFILE\.ssh\<YOUR_KEY_PAIR>.pem" -r `
     .\CloudForge-AWS-RHEL10-WebServer `
     ec2-user@<SOURCE_PUBLIC_IP>:/home/ec2-user/
   ```
3. **Run Automated Setup (Linux SSH Session)**
   ```bash
   cd ~/CloudForge-AWS-RHEL10-WebServer
   sed -i 's/\r$//' scripts/*.sh
   chmod +x scripts/setup-webserver.sh scripts/verify-webserver.sh
   sudo bash scripts/setup-webserver.sh
   ```
4. **Verify Source Web Server**
   ```bash
   bash scripts/verify-webserver.sh
   ```
   Then open `http://<SOURCE_PUBLIC_IP>/` in your browser.
5. **Create EBS Root Volume Snapshot**
   Follow [docs/ebs-snapshot.md](docs/ebs-snapshot.md) → create `RHEL10-CloudForge-Snapshot`.
6. **Create Custom AMI**
   Follow [docs/custom-ami.md](docs/custom-ami.md) → create `RHEL10-CloudForge-Custom-AMI` using **Create image**.
7. **Create EC2 Launch Template & Launch Second Instance**
   Follow [docs/launch-template.md](docs/launch-template.md) → create `RHEL10-CloudForge-Template` and launch `RHEL10-CloudForge-WebServer-02`.
8. **Verify Second EC2 Instance**
   Open `http://<SECOND_PUBLIC_IP>/` and confirm the identical CloudForge site loads without reinstalling Apache or copying files.

---

## Automation Scripts

- **[`scripts/setup-webserver.sh`](scripts/setup-webserver.sh)**: Verifies RHEL 10, checks DNF repositories, updates packages, installs/enables/starts `httpd`, safely checks for `firewalld` without risking SSH lockout, deploys `frontend/` (`index.html`, `css/`, `js/`, `assets/`) to `/var/www/html`, sets `root:apache` ownership (`755`/`644`), restores SELinux contexts, and validates port 80 and HTTP `200` via `curl`. Safe to rerun.
- **[`scripts/verify-webserver.sh`](scripts/verify-webserver.sh)**: Performs non-destructive checks for OS version, `httpd` RPM & service status, listening TCP port 80, `firewalld`/SELinux state, deployed HTML/CSS/JS/SVG files, and local HTTP `200` response. Returns a non-zero exit code if any critical check fails.

---

## Screenshots (Placeholders)

Add redacted screenshots after deploying to your own AWS account (blur/crop your **AWS Account ID**, **public IP addresses**, and **private key names** before committing):

- `[ ]` Source EC2 Instance running (`RHEL10-CloudForge-WebServer-01`)
- `[ ]` EC2 Security Group inbound rules (SSH TCP 22 restricted to My IP, HTTP TCP 80)
- `[ ]` `setup-webserver.sh` and `verify-webserver.sh` terminal output
- `[ ]` CloudForge website loaded via `http://<SOURCE_PUBLIC_IP>/`
- `[ ]` EBS Snapshot `RHEL10-CloudForge-Snapshot` in `Completed` state
- `[ ]` Custom AMI `RHEL10-CloudForge-Custom-AMI` in `Available` state
- `[ ]` EC2 Launch Template `RHEL10-CloudForge-Template` configuration
- `[ ]` Second EC2 Instance (`RHEL10-CloudForge-WebServer-02`) serving identical CloudForge website

---

## Challenges & Solutions

| Challenge | Solution Implemented |
| --- | --- |
| `firewalld` may not be installed on minimal RHEL cloud AMIs | Script checks `command -v firewall-cmd` and `rpm -q firewalld` before calling `firewall-cmd`, skipping gracefully when absent. |
| Risk of locking out SSH when enabling host firewall rules | Script checks and adds permanent `ssh` rule before adding `http` and reloading `firewalld`. |
| SELinux `403 Forbidden` denials on copied web assets | Uses `cp -a` instead of `mv`, enforces `root:apache` + `755`/`644`, and runs `restorecon -Rv /var/www/html`. |
| Brand logo legibility on dark navy theme | Uses official SVG brand logos with dark-background color tuning (white AWS wordmark + `#FF9900` smile, `#EE0000` modern Red Hat fedora, white GitHub mark) and JS fallback badges. |
| Windows CRLF line endings breaking Bash scripts | Repository scripts use LF endings and docs include `sed -i 's/\r$//' scripts/*.sh` safety step. |

---

## Security Considerations

- **Least-privilege SSH**: Restrict TCP 22 to your IP (`/32`) — avoid `0.0.0.0/0` for SSH.
- **No secrets in Git**: `.gitignore` blocks `.pem`, `.ppk`, `.key`, `.env`, and AWS credential files.
- **IAM Least Privilege**: Use an IAM user/role with scoped EC2 permissions rather than root account credentials.
- **Account ID Redaction**: Mask AWS Account IDs, key names, and public IPs in portfolio screenshots.
- **SELinux Enforcing**: Keep SELinux enforcing; fix file contexts with `restorecon` instead of disabling SELinux.

See [docs/troubleshooting.md](docs/troubleshooting.md) for diagnostics and security checks.

---

## Cost Considerations & Cleanup

Key AWS billing sources: running EC2 instances (including RHEL licensing), attached EBS volumes, incremental EBS snapshots (including the AMI backing snapshot), and public IPv4 hourly charges. EC2 Launch Templates themselves carry no charge.

Follow [docs/cleanup.md](docs/cleanup.md) to pause or safely remove resources when your demo is finished. **Do not delete AMIs or snapshots you still need for demonstrations.**

---

## Future Improvements

- Attach an **Application Load Balancer (ALB)** with **HTTPS/TLS** via AWS Certificate Manager (ACM).
- Add an **Auto Scaling Group (ASG)** backed by `RHEL10-CloudForge-Template` across multiple Availability Zones in `ap-south-1`.
- Move EC2 instances into **private subnets** and replace SSH with **AWS Systems Manager Session Manager**.
- Automate infrastructure provisioning with **Terraform** or **AWS CloudFormation**.
- Add a CI/CD pipeline (GitHub Actions) for shellcheck linting, HTML/CSS validation, and automated AMI builds (HashiCorp Packer).

---

## License

Licensed under the [MIT License](LICENSE). Third-party brand logos (AWS, Red Hat, Apache, Linux, HTML5, CSS3, Bash, GitHub) remain trademarks of their respective owners.
