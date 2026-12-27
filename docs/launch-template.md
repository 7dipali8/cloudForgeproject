# EC2 Launch Template & Second Instance Deployment Guide

This guide covers creating the reusable **EC2 Launch Template** referencing your custom AMI and launching the second EC2 instance (`RHEL10-CloudForge-WebServer-02`) without manually reinstalling Apache or copying website files again.

- **Launch Template Name:** `RHEL10-CloudForge-Template`
- **Custom AMI:** `RHEL10-CloudForge-Custom-AMI` (`<CUSTOM_AMI_ID>`)
- **Second EC2 Instance Name:** `RHEL10-CloudForge-WebServer-02`
- **Region:** `ap-south-1` (Mumbai)

---

## Part 1: Create the EC2 Launch Template

### Option A: AWS Console Actions

1. Navigate to **AWS Console → EC2 → Instances → Launch Templates** (`ap-south-1`).
2. Click **Create launch template**.
3. **Launch template name and description**
   - **Launch template name**: `RHEL10-CloudForge-Template`
   - **Template version description**: `v1 — RHEL 10 + Apache + CloudForge static website`
   - Optional: Check **Provide guidance to help me set up a template that I can use with EC2 Auto Scaling** if planning future ASG expansion.
4. **Application and OS Images (AMI)**
   - Click **My AMIs → Owned by me**.
   - Select **`RHEL10-CloudForge-Custom-AMI`**.
5. **Instance type**
   - Select **`t3.micro`** (must be architecture-compatible with your custom AMI, e.g., `x86_64`).
6. **Key pair (login)**
   - Select `<YOUR_KEY_PAIR>` (same key pair or a dedicated one for SSH verification).
7. **Network settings**
   - **Subnet**: Select your public subnet `<SUBNET_ID>` in the target VPC `<VPC_ID>` *(or leave "Don't include in launch template" if specifying subnet at launch time)*.
   - **Firewall (security groups)**: Select **Select existing security group** → choose **`cloudforge-rhel10-web-sg`** (`<SECURITY_GROUP_ID>`).
   - Expand **Advanced network configuration**:
     - **Auto-assign public IP**: **Enable** *(for public browser verification of WebServer-02)*.
8. **Storage (volumes)**
   - Keep the AMI's root EBS volume (`gp3`, `10 GiB` or matching source AMI).
9. **Resource tags (Optional)**
   - Add tag `Project` = `CLOUDFORGE`, Resource types: `Instances`, `Volumes`.
10. Click **Create launch template**.

### Option B: AWS CLI Alternative

```powershell
# Prepare launch template data JSON (use placeholders for your environment)
$templateData = @{
  ImageId           = "<CUSTOM_AMI_ID>"
  InstanceType      = "t3.micro"
  KeyName           = "<YOUR_KEY_PAIR>"
  NetworkInterfaces = @(
    @{
      DeviceIndex              = 0
      AssociatePublicIpAddress = $true
      SubnetId                 = "<SUBNET_ID>"
      Groups                   = @("<SECURITY_GROUP_ID>")
    }
  )
  TagSpecifications = @(
    @{
      ResourceType = "instance"
      Tags         = @(
        @{ Key = "Project"; Value = "CLOUDFORGE" }
      )
    }
  )
} | ConvertTo-Json -Depth 6

# Write JSON to a temporary local file (outside repo or ignored)
$tmpJson = Join-Path $env:TEMP "cloudforge-lt.json"
$templateData | Set-Content -Path $tmpJson -Encoding UTF8

# Create the Launch Template
aws ec2 create-launch-template `
  --region ap-south-1 `
  --launch-template-name "RHEL10-CloudForge-Template" `
  --version-description "v1 - RHEL 10 + Apache + CloudForge" `
  --launch-template-data "file://$tmpJson"

Remove-Item -Force $tmpJson
```

*(Note: Verify the VPC of `<SUBNET_ID>` matches the VPC of `<SECURITY_GROUP_ID>`.)*

---

## Part 2: Launch the Second EC2 Instance (`RHEL10-CloudForge-WebServer-02`)

### Option A: AWS Console Actions

1. Navigate to **EC2 → Launch Templates**.
2. Select **`RHEL10-CloudForge-Template`**.
3. Click **Actions → Launch instance from template**.
4. Confirm template **Version** is `1` (or `Default`).
5. Under **Summary → Number of instances**: `1`.
6. Under **Resource tags → Add new tag**:
   - Key: `Name` | Value: `RHEL10-CloudForge-WebServer-02`
7. Review that **AMI** shows `RHEL10-CloudForge-Custom-AMI`, **Security group** shows `cloudforge-rhel10-web-sg`, and **Auto-assign public IP** is enabled.
8. Click **Launch instance**.

### Option B: AWS CLI Alternative

```powershell
aws ec2 run-instances `
  --region ap-south-1 `
  --launch-template "LaunchTemplateName=RHEL10-CloudForge-Template,Version=1" `
  --tag-specifications "ResourceType=instance,Tags=[{Key=Name,Value=RHEL10-CloudForge-WebServer-02},{Key=Project,Value=CLOUDFORGE}]"
```

---

## Part 3: Verify `RHEL10-CloudForge-WebServer-02`

Do **NOT** reinstall Apache or copy frontend files onto this server.

### 1. AWS Console Checks
- **Instance state**: `Running`
- **Status checks**: `2/2 checks passed`
- **AMI ID**: Matches `<CUSTOM_AMI_ID>` (`RHEL10-CloudForge-Custom-AMI`)
- **Security group**: Matches `cloudforge-rhel10-web-sg`
- Record the new **Public IPv4 address** (`<SECOND_PUBLIC_IP>`).

### 2. SSH & Linux Verification (Windows PowerShell → Linux)

```powershell
ssh -i "$env:USERPROFILE\.ssh\<YOUR_KEY_PAIR>.pem" ec2-user@<SECOND_PUBLIC_IP>
```

Inside the second EC2 instance:

```bash
# Confirm RHEL 10 OS
cat /etc/redhat-release

# Confirm Apache is already installed, enabled, and running (no manual install!)
rpm -q httpd
systemctl is-enabled httpd
systemctl is-active httpd

# Confirm port 80 is listening
sudo ss -tlnp | grep ':80'

# Confirm CloudForge files and SVG brand logos are already present
ls -la /var/www/html
ls -la /var/www/html/assets/icons

# Confirm local HTTP 200 and content
curl -sS -o /dev/null -w "%{http_code}\n" http://127.0.0.1/
curl -fsS http://127.0.0.1/ | grep -i "Building on the"

# Optional: if the repo was copied into the source instance's home dir, run verify-webserver.sh
bash ~/CloudForge-AWS-RHEL10-WebServer/scripts/verify-webserver.sh
```

### 3. Browser Verification

Open on your local computer:

```text
http://<SECOND_PUBLIC_IP>/
```

Confirm the exact same **CLOUDFORGE** website loads with dark navy styling, red accents, and crisp SVG brand logos — proving the reusable golden-image pipeline worked end-to-end without manual configuration.
