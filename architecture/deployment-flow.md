# CLOUDFORGE Deployment Flow

This document outlines the end-to-end execution order for deploying the **CLOUDFORGE** infrastructure in `ap-south-1` (Mumbai).

## Phase-by-Phase Workflow

```mermaid
flowchart LR
    P1["1. Launch<br/>Source EC2<br/>(RHEL 10)"] --> P2["2. SSH & Run<br/>setup-webserver.sh"]
    P2 --> P3["3. Verify<br/>verify-webserver.sh<br/>& Browser HTTP"]
    P3 --> P4["4. Create EBS<br/>Snapshot"]
    P4 --> P5["5. Create<br/>Custom AMI"]
    P5 --> P6["6. Create EC2<br/>Launch Template"]
    P6 --> P7["7. Launch<br/>WebServer-02"]
    P7 --> P8["8. Verify Clone<br/>& Clean Up"]
```

## Stage Summary

| Stage | Action Type | Reference Guide | Exit Gate / Success Criteria |
| --- | --- | --- | --- |
| 1 | AWS Console / CLI | [docs/aws-ec2-deployment.md](../docs/aws-ec2-deployment.md) | Source RHEL 10 EC2 instance is `running`, `2/2` status checks passed, SG restricts TCP 22 to My IP and allows TCP 80. |
| 2 | Linux (SSH) | [docs/rhel10-configuration.md](../docs/rhel10-configuration.md) | `scripts/setup-webserver.sh` finishes with `[SUCCESS]`. |
| 3 | Linux + Browser | [docs/apache-setup.md](../docs/apache-setup.md) | `scripts/verify-webserver.sh` reports `0 FAIL`; CloudForge site loads over `http://<SOURCE_PUBLIC_IP>/`. |
| 4 | AWS Console / CLI | [docs/ebs-snapshot.md](../docs/ebs-snapshot.md) | Snapshot `RHEL10-CloudForge-Snapshot` reaches `Completed` state. |
| 5 | AWS Console / CLI | [docs/custom-ami.md](../docs/custom-ami.md) | Custom AMI `RHEL10-CloudForge-Custom-AMI` reaches `Available` state. |
| 6 | AWS Console / CLI | [docs/launch-template.md](../docs/launch-template.md) | Launch Template `RHEL10-CloudForge-Template` created with custom AMI, VPC, SG, key pair, and public IPv4 enabled. |
| 7 | AWS Console / CLI | [docs/launch-template.md](../docs/launch-template.md) | `RHEL10-CloudForge-WebServer-02` launched from template reaches `running` and `2/2` status checks passed. |
| 8 | Linux + Browser | [docs/troubleshooting.md](../docs/troubleshooting.md) & [docs/cleanup.md](../docs/cleanup.md) | `http://<SECOND_PUBLIC_IP>/` serves the exact CloudForge site with zero manual Apache setup; unused resources cleaned up safely. |
