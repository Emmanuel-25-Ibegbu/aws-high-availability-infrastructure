# Deployment Guide: High Availability AWS Infrastructure

This guide lists the settings I used, in build order, and why each part is there.

> [!NOTE]
> Resource IDs, IP addresses and keys are left out. Use your own values.

## Contents

1. [Network](#1-network)
2. [Storage, Jump Server and Datadog](#2-storage-jump-server-and-datadog)
3. [Load Balancer and Auto Scaling](#3-load-balancer-and-auto-scaling)
4. [DNS](#4-dns)
5. [HTTPS](#5-https)
6. [Alerts](#6-alerts)
7. [Cleanup](#7-cleanup)

---

## 1. Network

### 1.1 VPC

| Setting | Value |
| --- | --- |
| Name | `nuel.com-vpc.002` |
| IPv4 CIDR | `10.0.0.0/16` |

Why: the VPC gives the project its own private network on AWS.

### 1.2 Subnets

| Name | Zone | CIDR | Holds |
| --- | --- | --- | --- |
| `nuel.com-ha-public-subnet1` | us-east-1a | `10.0.1.0/24` | Load balancer, jump server, NAT Gateway |
| `nuel.com-ha-public-subnet2` | us-east-1b | `10.0.2.0/24` | Load balancer |
| `nuel.com-ha-private-subnet1` | us-east-1a | `10.0.10.0/24` | Web servers |
| `nuel.com-ha-private-subnet2` | us-east-1b | `10.0.20.0/24` | Web servers |

Why: two zones keep the site running if one data center fails. Private subnets keep the web servers off the internet.

### 1.3 Gateways

| Gateway | Name | Placed in |
| --- | --- | --- |
| Internet Gateway | `nuel.com-002-ha-internet-gateway` | Attached to the VPC |
| NAT Gateway | `nuel.com-002-ha-nat-gateway` | Public subnet 1, with an Elastic IP |

Why: the Internet Gateway serves public traffic. The NAT Gateway lets private servers download updates without accepting connections from outside.

### 1.4 Route tables

| Route table | Default route (`0.0.0.0/0`) | Subnets |
| --- | --- | --- |
| `nuel.com-002-ha-public-route-table` | Internet Gateway | Both public subnets |
| `nuel.com-002-ha-private-route-table` | NAT Gateway | Both private subnets |

![VPC resource map](images/vpc-resource-map.png)

### 1.5 Security groups

| Group | Inbound rule | Source |
| --- | --- | --- |
| `loadbalancer-sg` | HTTP 80, HTTPS 443 | `0.0.0.0/0` |
| `public-sg` | SSH 22 | My IP |
| `nuel.com-002-private-sg` | HTTP 80 | `loadbalancer-sg` |
| `nuel.com-002-private-sg` | SSH 22 | `public-sg` |
| `nuel.com-002-private-sg` | NFS 2049 | `nuel.com-002-private-sg` |

Why: web servers accept web traffic only from the load balancer, and SSH only from the jump server.

---

## 2. Storage, Jump Server and Datadog

### 2.1 EFS file system

| Setting | Value |
| --- | --- |
| Name | `nuel-shared-efs` |
| Mount targets | Private subnets in us-east-1a and us-east-1b |
| Security group | `nuel.com-002-private-sg` |
| Access point | `nuel-efs-access-point` |

Why: a server's own disk is lost when Auto Scaling replaces it. EFS keeps files outside the servers and can be reached from both zones.

![EFS mount targets in both zones](images/efs-mount-targets.png)

### 2.2 SSH key

```bash
ssh-keygen -t rsa -b 4096 -f nuel.com-002-key
```

Import the `.pub` file in the EC2 console under Key Pairs. Keep the private key on your own machine and never commit it.

### 2.3 Jump server

| Setting | Value |
| --- | --- |
| Name | `nuel.com-002-ha-bastion-host` |
| OS | Ubuntu 24.04 LTS |
| Instance type | `t2.micro` |
| Subnet | Public subnet 1 |
| Public IP | Enabled |
| Security group | `public-sg` |
| User data | Datadog agent install command |

Connect to it:

```bash
ssh -i nuel.com-002-key ubuntu@<JUMP_SERVER_PUBLIC_IP>
```

Check that the Datadog agent is running:

```bash
sudo systemctl status datadog-agent
```

Why: administrators get one controlled way in, and the web servers never face the internet.

---

## 3. Load Balancer and Auto Scaling

### 3.1 Server image

I created an image named `lcc-website-image` from the working Link Creators Club web server.

Why: every new server starts from the same tested setup.

### 3.2 Target group

| Setting | Value |
| --- | --- |
| Name | `nuel-com-002-ha-web-app-tg` |
| Protocol and port | HTTP 80 |
| Health check path | `/` |

### 3.3 Launch template

| Setting | Value |
| --- | --- |
| Name | `nuel.com-002-web-app-launch-template` |
| Image | `lcc-website-image` |
| Instance type | `t2.small` |
| Storage | 8 GiB |
| Security group | `nuel.com-002-private-sg` |
| User data | [web-server-user-data.sh](../scripts/web-server-user-data.sh) |

I first created the template on standard Ubuntu 24.04, then switched it to `lcc-website-image` so every new server starts with the website already on it.

### 3.4 Application Load Balancer

| Setting | Value |
| --- | --- |
| Name | `nuel-com-002-web-app-alb` |
| Scheme | Internet-facing |
| Subnets | Both public subnets |
| Security group | `loadbalancer-sg` |
| Listener | HTTP 80, forward to the target group |

![Load balancer across two zones](images/load-balancer.png)

### 3.5 Auto Scaling group

| Setting | Value |
| --- | --- |
| Name | `nuel.com-002-web-app-asg` |
| Subnets | Both private subnets |
| Desired, minimum, maximum | 2, 2, 6 |
| Scaling rule | Average CPU at 70 percent |

Why: the group adds servers when demand rises and replaces any server that fails.

---

## 4. DNS

1. Create a public hosted zone for `nuel.site` in Route 53.
2. Copy its four name servers into Namecheap under Custom DNS.
3. Create an alias A record for `linkcreatorsclub` that points to the load balancer.

Why: the alias record follows the load balancer, whose IP addresses can change.

---

## 5. HTTPS

1. Request a public certificate in AWS Certificate Manager for `nuel.site` and `*.nuel.site`.
2. Validate it through DNS with the Route 53 button.
3. Add an HTTPS 443 listener to the load balancer with that certificate.
4. Change the HTTP 80 listener to a permanent redirect (301) to HTTPS.

The load balancer's own AWS address shows a certificate name error over HTTPS. This is expected, because the certificate covers only `nuel.site` and its subdomains.

---

## 6. Alerts

| Setting | Value |
| --- | --- |
| Metric | `avg:system.cpu.user{*} by {host}` |
| Warning | Above 70 percent |
| Alert | Above 80 percent |
| Sent to | The `002-system-alert` Slack channel, through the Datadog integration |

I tested the alert with a CPU load test on the jump server:

```bash
sudo apt-get install stress -y
stress --cpu 4 --timeout 300s
```

Datadog posted this message when CPU came back down. The graph shows the spike that triggered the alert.

![CPU spike and recovery in Slack](images/slack-cpu-alert.png)

---

## 7. Cleanup

Delete resources in this order so nothing keeps charging you:

1. Auto Scaling group, then the launch template
2. Load balancer, then the target group
3. Jump server
4. EFS file system
5. NAT Gateway, then release its Elastic IP
6. Server image and its snapshot
7. Route 53 hosted zone, once the domain no longer uses it
8. VPC
