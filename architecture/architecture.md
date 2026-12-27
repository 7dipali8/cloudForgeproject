# CLOUDFORGE Architecture Documentation

## Overview

**CLOUDFORGE** demonstrates a repeatable, image-based ("golden image") web server deployment on **Amazon Web Services (AWS)** in the **Mumbai (`ap-south-1`)** region using **Red Hat Enterprise Linux 10 (RHEL 10)** and **Apache HTTP Server (`httpd`)**.

Instead of manually reinstalling packages and copying website files on every new server, the architecture captures a verified source instance into a reusable **Custom AMI** backed by an **EBS Snapshot**, then launches identical servers through an **EC2 Launch Template**.

## System Architecture Diagram

```mermaid
flowchart TD
    Admin["Developer / Administrator"]
    Viewer["Website Visitors / Browser"]

    subgraph AWS["AWS Region: ap-south-1 (Mumbai)"]
        SG["AWS Security Group<br/>Inbound: TCP 22 (My IP)<br/>Inbound: TCP 80 (HTTP)"]

        subgraph Source["Source Server Provisioning"]
            EC2_01["Source EC2 Instance<br/>RHEL 10"]
            HTTPD_01["Apache HTTP Server (httpd)<br/>TCP 80"]
            SITE_01["CloudForge Frontend<br/>/var/www/html"]
        end

        subgraph Golden["Immutable Image Pipeline"]
            SNAP["EBS Root Volume Snapshot<br/>RHEL10-CloudForge-Snapshot"]
            AMI["Custom AMI<br/>RHEL10-CloudForge-Custom-AMI"]
            LT["EC2 Launch Template<br/>RHEL10-CloudForge-Template"]
        end

        subgraph Clone["Replicated Server Provisioning"]
            EC2_02["Second EC2 Instance<br/>RHEL10-CloudForge-WebServer-02<br/>RHEL 10 + Apache + CloudForge"]
        end
    end

    Admin -->|"SSH (TCP 22)"| SG
    Viewer -->|"HTTP (TCP 80)"| SG
    SG --> EC2_01
    EC2_01 --> HTTPD_01 --> SITE_01
    EC2_01 -->|"Point-in-time Backup"| SNAP
    EC2_01 -->|"Create Image Workflow"| AMI
    SNAP -.->|"Root Block Mapping Reference"| AMI
    AMI --> LT
    LT -->|"Launch Instance"| EC2_02
    SG --> EC2_02
```

## Component Responsibilities

| Layer | Component | Purpose |
| --- | --- | --- |
| Access Control | AWS Security Group | Stateful virtual firewall at the EC2 ENI level allowing SSH (TCP 22) only from administrator IP and HTTP (TCP 80) for website traffic. |
| Compute (Source) | Source EC2 (`RHEL 10`) | Clean baseline instance configured once via `scripts/setup-webserver.sh`. |
| Operating System | Red Hat Enterprise Linux 10 | Enterprise Linux base managed via `dnf`, `systemctl`, `rpm`, and SELinux. |
| Web Tier | Apache HTTP Server (`httpd`) | Serves static HTML5, CSS3, JS, and SVG brand assets from `/var/www/html` on TCP port 80. |
| Backup | EBS Snapshot (`RHEL10-CloudForge-Snapshot`) | Incremental point-in-time block storage backup of the configured root volume. |
| Image | Custom AMI (`RHEL10-CloudForge-Custom-AMI`) | Reusable machine image combining the root volume snapshot, boot metadata, and block device mappings. |
| Automation Template | EC2 Launch Template (`RHEL10-CloudForge-Template`) | Versioned launch blueprint specifying AMI, instance type, key pair, VPC/subnet, Security Group, and root EBS settings. |
| Compute (Clone) | Second EC2 (`RHEL10-CloudForge-WebServer-02`) | Launches pre-configured and immediately serves the CloudForge website without manual installation. |

## Network Security Model

- **SSH (`TCP 22`)**: Inbound allowed strictly from `<YOUR_PUBLIC_IP>/32` (My IP). Key-pair authentication only.
- **HTTP (`TCP 80`)**: Inbound allowed from intended audience (`0.0.0.0/0` only for public testing/portfolio demos; restrict to corporate CIDR or load balancer in production).
- **Outbound**: Standard default allow-all rule so `dnf` can reach AWS RHUI repositories in `ap-south-1`.
- **Host Firewall (`firewalld`)**: Handled defensively by `scripts/setup-webserver.sh` — configured only if installed and active, without ever locking out SSH.
- **SELinux**: Kept enabled; `restorecon -Rv /var/www/html` ensures proper `httpd_sys_content_t` file contexts.

## Trust Boundaries & Secrets Handling

- No AWS access keys, secret keys, account IDs, `.pem` private keys, or live public IPs are committed to Git.
- Local SSH private keys are stored outside the repository with restricted OS permissions.
- Future production enhancements can add HTTPS (TLS) via Application Load Balancer + ACM and move EC2 instances into private subnets behind an ALB.
