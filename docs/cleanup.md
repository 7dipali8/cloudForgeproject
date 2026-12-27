# AWS Cost Management & Safe Cleanup Guide

Running cloud infrastructure continuously incurs charges even for small portfolio projects. Follow this guide to understand potential AWS billing items and safely clean up resources when your demonstration is finished.

> **Important:** Do **not** delete your Custom AMI or EBS snapshots while you still need them for your portfolio demonstration, interview walkthrough, or verification screenshots.

---

## Potential AWS Charges Explained

| AWS Resource | How It Is Billed | Cost Control Tip |
| --- | --- | --- |
| **EC2 Instances** (`WebServer-01`, `WebServer-02`) | Per-second/hour while in `running` state (compute + **RHEL license surcharge** on On-Demand RHEL AMIs) | Stop instances when idle; terminate when demo is complete. |
| **EBS Volumes** (root volume per instance) | Per GB-month allocated (`gp3`), **billed even when the instance is stopped** | Keep volume minimal (10 GiB); terminate unused instances with `Delete on termination` enabled. |
| **EBS Snapshots** (`RHEL10-CloudForge-Snapshot` + AMI-backed snapshot) | Per GB-month of compressed incremental data stored | Delete duplicate or outdated snapshots once verified unnecessary. |
| **Public IPv4 Addresses** | AWS charges per hour for **in-use and idle public IPv4 addresses** | Stopping/terminating instances releases ephemeral public IPv4 addresses automatically. Do not leave unattached Elastic IPs allocated. |
| **Custom AMI** (`RHEL10-CloudForge-Custom-AMI`) | No separate AMI fee — you pay only for its **underlying EBS snapshot(s)** | Deregister the AMI first before deleting its backing snapshot. |
| **EC2 Launch Template** (`RHEL10-CloudForge-Template`) | **Free** (no AWS charge for storing launch templates) | Keep it for reference or delete for workspace tidiness. |

---

## Phase 1: Keep Demo Ready (Pause Running Compute Only)

If you want to pause active EC2 charges while keeping your image and servers intact:

1. **AWS Console → EC2 → Instances** (`ap-south-1`).
2. Select `RHEL10-CloudForge-WebServer-01` and `RHEL10-CloudForge-WebServer-02`.
3. Click **Instance state → Stop instance**.
   - Compute and public IPv4 charges pause immediately.
   - *(Root EBS volumes and snapshots remain billed at low GB-month rates.)*

---

## Phase 2: Full Cleanup (Only After Demo & Screenshots Are Complete)

Follow this exact order to avoid orphaned resources or dependency errors:

### 1. Terminate EC2 Instances
- **Console**: EC2 → Instances → select `RHEL10-CloudForge-WebServer-01` and `RHEL10-CloudForge-WebServer-02` → **Instance state → Terminate instance**.
- **CLI**:
  ```powershell
  aws ec2 terminate-instances --region ap-south-1 --instance-ids "<SOURCE_INSTANCE_ID>" "<SECOND_INSTANCE_ID>"
  ```
- Wait for both instances to reach `terminated`, then confirm no unattached EBS volumes remain under **EC2 → Volumes** (`available` state).

### 2. Deregister Custom AMI *(Only if no longer needed)*
- **Console**: EC2 → Images → AMIs → select `RHEL10-CloudForge-Custom-AMI` → **Actions → Deregister AMI**.
- **CLI**:
  ```powershell
  aws ec2 deregister-image --region ap-south-1 --image-id "<CUSTOM_AMI_ID>"
  ```

### 3. Delete EBS Snapshots *(Only after AMI is deregistered)*
- **Console**: EC2 → Elastic Block Store → Snapshots → select `RHEL10-CloudForge-Snapshot` and the AMI-backed snapshot → **Actions → Delete snapshot**.
- **CLI**:
  ```powershell
  aws ec2 delete-snapshot --region ap-south-1 --snapshot-id "<SNAPSHOT_ID>"
  ```

### 4. Delete Launch Template (Optional — Free)
- **Console**: EC2 → Launch Templates → select `RHEL10-CloudForge-Template` → **Actions → Delete template**.
- **CLI**:
  ```powershell
  aws ec2 delete-launch-template --region ap-south-1 --launch-template-name "RHEL10-CloudForge-Template"
  ```

### 5. Delete Security Group (After Instances Are Terminated)
- **Console**: EC2 → Network & Security → Security Groups → select `cloudforge-rhel10-web-sg` → **Actions → Delete security groups**.
- **CLI**:
  ```powershell
  aws ec2 delete-security-group --region ap-south-1 --group-id "<SECURITY_GROUP_ID>"
  ```

### 6. Delete Unused Key Pair & Elastic IPs (If Any)
- Check **EC2 → Network & Security → Elastic IPs** — release any unattached IPv4 addresses immediately.
- Delete `<YOUR_KEY_PAIR>` from **EC2 → Key Pairs** if no longer needed, and remove local `.pem` securely.

### 7. Final Billing Verification
- Open **AWS Billing and Cost Management → Bills / Cost Explorer** 24–48 hours later to confirm zero unexpected running charges in `ap-south-1`.
