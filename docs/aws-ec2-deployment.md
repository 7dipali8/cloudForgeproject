# AWS EC2 Deployment Guide (Source Instance)

This guide covers launching the source **Red Hat Enterprise Linux 10** EC2 instance in **AWS Region `ap-south-1` (Mumbai)**, configuring its Security Group, connecting via SSH from Windows PowerShell, and transferring the repository.

> **Important:** Use placeholders (`<YOUR_KEY_PAIR>`, `<SOURCE_PUBLIC_IP>`, `<VPC_ID>`, `<SUBNET_ID>`, `<SECURITY_GROUP_ID>`) for your own environment. Never commit `.pem` key files, AWS credentials, account IDs, or live public IPs to Git.

---

## Option A: AWS Console Actions (Click-by-Click)

1. **Select Region**
   - Sign in to the AWS Management Console.
   - In the top-right region selector, choose **Asia Pacific (Mumbai) `ap-south-1`**.

2. **Open EC2 Launch Wizard**
   - Navigate to **Services → EC2 → Instances → Launch instances**.

3. **Name and Tags**
   - **Name**: `RHEL10-CloudForge-WebServer-01`

4. **Application and OS Images (AMI)**
   - Under **Quick Start**, select **Red Hat** (or search **AMI Catalog** for `RHEL-10` owned by Red Hat, owner ID `309956199498`).
   - Confirm the AMI description references **Red Hat Enterprise Linux 10** (x86_64, HVM, gp3/gp2 EBS).
   - Verify Architecture is **64-bit (x86)** (or match your chosen instance type).

5. **Instance Type**
   - Select **`t3.micro`** (cost-conscious for testing/demo) or **`t3.small`** (extra headroom for faster `dnf` updates).
   - Note: Confirm RHEL licensing / Free Tier eligibility in your account's billing console before launching.

6. **Key Pair (Login)**
   - Choose **Create new key pair** (or select an existing one).
   - Name: `<YOUR_KEY_PAIR>` (for example, `cloudforge-rhel10-key`).
   - Type: **RSA** (or **ED25519**).
   - Format: **`.pem`** (works directly with Windows OpenSSH in PowerShell).
   - Store the downloaded `.pem` file outside your Git repository (for example, `C:\Users\<USER>\.ssh\<YOUR_KEY_PAIR>.pem`).

7. **Network Settings**
   - Click **Edit**.
   - **VPC**: Default VPC (or your target public VPC `<VPC_ID>`).
   - **Subnet**: A public subnet in `ap-south-1` (`<SUBNET_ID>`).
   - **Auto-assign public IP**: **Enable** (required for direct browser HTTP testing and SSH without a bastion).
   - **Firewall (security groups)**: Select **Create security group**.
     - Security group name: `cloudforge-rhel10-web-sg`
     - Description: `Allow SSH from admin IP and HTTP 80 for CloudForge`
     - **Inbound rule 1**:
       - Type: `SSH` | Protocol: `TCP` | Port: `22` | Source type: **My IP** (`<YOUR_PUBLIC_IP>/32`)
     - **Inbound rule 2**:
       - Type: `HTTP` | Protocol: `TCP` | Port: `80` | Source type: `Anywhere-IPv4` (`0.0.0.0/0`) for public demo testing *(restrict to your IP/CIDR if keeping private)*.
     - **Outbound rule**: Leave default (`All traffic` to `0.0.0.0/0`) so `dnf` can reach AWS RHUI package repositories.

8. **Configure Storage**
   - Root volume: **10 GiB** (or AMI default, e.g., 10 GiB) **`gp3`** EBS volume.
   - Keep **Delete on termination** enabled for the temporary root volume (we will create a separate EBS snapshot and custom AMI later).

9. **Launch Instance**
   - Review the **Summary** panel.
   - Click **Launch instance**.
   - Open **View all instances** and wait until:
     - **Instance state**: `Running`
     - **Status check**: `2/2 checks passed` (or `3/3` depending on console view)
   - Copy the **Public IPv4 address** (`<SOURCE_PUBLIC_IP>`).

---

## Option B: AWS CLI Commands (Optional Alternative)

Run these locally after configuring `aws configure` (never pass credentials inline in scripts):

```powershell
# 1. Verify active region
aws configure set region ap-south-1

# 2. Find the latest official Red Hat Enterprise Linux 10 x86_64 AMI in ap-south-1
$RHEL10_AMI = aws ec2 describe-images `
  --region ap-south-1 `
  --owners 309956199498 `
  --filters "Name=name,Values=RHEL-10.*_HVM-*-x86_64-*" "Name=state,Values=available" `
  --query "sort_by(Images, &CreationDate)[-1].ImageId" `
  --output text
Write-Host "Latest RHEL 10 AMI: $RHEL10_AMI"

# 3. Create Security Group in your VPC
$SG_ID = aws ec2 create-security-group `
  --group-name "cloudforge-rhel10-web-sg" `
  --description "Allow SSH from admin IP and HTTP 80 for CloudForge" `
  --vpc-id "<VPC_ID>" `
  --query "GroupId" --output text

# 4. Add inbound rules (replace <YOUR_PUBLIC_IP> with your IPv4 address)
aws ec2 authorize-security-group-ingress `
  --group-id $SG_ID --protocol tcp --port 22 --cidr "<YOUR_PUBLIC_IP>/32"

aws ec2 authorize-security-group-ingress `
  --group-id $SG_ID --protocol tcp --port 80 --cidr "0.0.0.0/0"

# 5. Launch the source EC2 instance
aws ec2 run-instances `
  --image-id $RHEL10_AMI `
  --instance-type t3.micro `
  --key-name "<YOUR_KEY_PAIR>" `
  --security-group-ids $SG_ID `
  --subnet-id "<SUBNET_ID>" `
  --associate-public-ip-address `
  --block-device-mappings '[{"DeviceName":"/dev/sda1","Ebs":{"VolumeSize":10,"VolumeType":"gp3","DeleteOnTermination":true}}]' `
  --tag-specifications 'ResourceType=instance,Tags=[{Key=Name,Value=RHEL10-CloudForge-WebServer-01}]'
```

*(Confirm the root device name of your selected AMI with `aws ec2 describe-images --image-ids $RHEL10_AMI --query "Images[0].RootDeviceName" --output text` before launching.)*

---

## Connecting via SSH (Windows PowerShell)

1. **Restrict Private Key File Permissions** (Windows OpenSSH rejects overly permissive keys):

```powershell
$keyPath = "$env:USERPROFILE\.ssh\<YOUR_KEY_PAIR>.pem"
icacls $keyPath /inheritance:r
icacls $keyPath /grant:r "$($env:USERNAME):(R)"
```

2. **Connect to the RHEL 10 Instance** (default user on official AWS RHEL AMIs is `ec2-user`):

```powershell
ssh -i "$env:USERPROFILE\.ssh\<YOUR_KEY_PAIR>.pem" ec2-user@<SOURCE_PUBLIC_IP>
```

Type `yes` when prompted to trust the host fingerprint on first connection.

---

## Copying the CloudForge Project to EC2 (Windows PowerShell)

From your local machine (inside `d:\cloudForgeproject`):

```powershell
scp -i "$env:USERPROFILE\.ssh\<YOUR_KEY_PAIR>.pem" -r `
  .\CloudForge-AWS-RHEL10-WebServer `
  ec2-user@<SOURCE_PUBLIC_IP>:/home/ec2-user/
```

*(Alternatively, clone from your GitHub repository directly on the EC2 instance once pushed.)*

---

## Initial Verification Commands (Linux SSH Session)

```bash
# Confirm OS identity and version
cat /etc/redhat-release
grep -E '^(ID|VERSION_ID|PRETTY_NAME)=' /etc/os-release

# Check kernel, uptime, and disk space
uname -r
lsblk
df -h /

# Confirm outbound network & RHUI repository reachability
sudo dnf repolist --enabled
```

## Troubleshooting Highlights

- **`Permission denied (publickey)`**: Ensure username is `ec2-user` and key path matches the EC2 key pair selected at launch.
- **`Connection timed out` on port 22**: Your public IP may have changed; update the Security Group SSH rule to your current IP (`My IP`). Confirm the subnet has an Internet Gateway route (`0.0.0.0/0 -> igw-...`).
- **`UNPROTECTED PRIVATE KEY FILE`**: Re-run the `icacls` commands above in PowerShell.

For full diagnostics, see [troubleshooting.md](troubleshooting.md).
