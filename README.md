# High Availability AWS Infrastructure and Security

A two-tier web application on AWS that runs across two Availability Zones. Web servers sit in private subnets behind a load balancer, scale with demand and send alerts to Slack.

Site: [linkcreatorsclub.nuel.site](https://linkcreatorsclub.nuel.site) (taken down because the project is completed)

---

## 1. What the Project Is

A website on one server goes offline when that server fails. This project spreads the site across two data centers, keeps the web servers off the public internet and replaces a failed server without anyone stepping in.

- Built: August 17 to September 1, 2026
- Region: us-east-1 (us-east-1a and us-east-1b)
- Status: Completed, site taken down

This is the highly available version of my single-server build, [aws-hardened-web-server](https://github.com/Emmanuel-25-Ibegbu/aws-hardened-web-server).

---

## 2. Architecture Diagram

![Architecture diagram](docs/images/architecture.gif)

How a request travels:

1. Route 53 sends the visitor to the load balancer.
2. The load balancer handles HTTPS and redirects plain HTTP to HTTPS.
3. It passes the request to a healthy web server in one of two private subnets.
4. The web servers reach the internet only through the NAT Gateway, and nothing on the internet can start a connection to them.

---

## 3. AWS Services and Tools Used

| Area | Tool | Purpose |
| --- | --- | --- |
| Network | Amazon VPC, 4 subnets, Internet Gateway, NAT Gateway | Separates public and private traffic |
| Compute | Amazon EC2, launch template, custom AMI | Builds every web server the same way |
| Scaling | Auto Scaling group | Keeps 2 to 6 servers running |
| Traffic | Application Load Balancer | Spreads requests and checks server health |
| Storage | Amazon EFS | File storage reachable from both zones |
| DNS | Route 53, Namecheap | Points the domain to the load balancer |
| TLS | AWS Certificate Manager | HTTPS certificate for nuel.site and its subdomains |
| Access | Jump server (bastion host) | One guarded way in for administrators |
| Monitoring | Datadog, Slack | CPU metrics and alerts |

---

## 4. Security Design

Each security group accepts traffic only from the layer in front of it.

| Security group | Allows | From |
| --- | --- | --- |
| Load balancer | HTTP 80, HTTPS 443 | The internet |
| Jump server | SSH 22 | My IP address only |
| Web servers | HTTP 80 | The load balancer |
| Web servers | SSH 22 | The jump server |
| Web servers and EFS | NFS 2049 | The same security group |

The web servers have no public IP address.

---

## 5. How I Built It

1. Network. I created the VPC with two public and two private subnets across two zones, then set up the Internet Gateway, NAT Gateway and route tables.
2. Storage and access. I created the EFS file system with a mount target in each zone, then launched the jump server with the Datadog agent.
3. Application. I made an image of the working web server, set the launch template to use it, then added the load balancer and the Auto Scaling group.
4. DNS. I moved nuel.site to Route 53 and pointed the subdomain at the load balancer.
5. HTTPS. I issued the certificate, added the HTTPS listener and redirected HTTP to it.
6. Alerting. I connected Datadog to Slack and tested the alert with a CPU load test.

Settings for every step: [Deployment guide](docs/deployment-guide.md)

---

## 6. Results

- The site loaded over HTTPS on its own domain through the load balancer.
- The load balancer and Auto Scaling group covered both Availability Zones.
- A load test pushed CPU to 99 percent, and Datadog sent the alert to Slack.

Network layout, with public and private subnets in both zones:

![VPC resource map](docs/images/vpc-resource-map.png)

Datadog's recovery message in Slack after the load test. The graph shows the CPU spike that triggered the alert:

![CPU spike and recovery in Slack](docs/images/slack-cpu-alert.png)

### Finding: certificate warning on the AWS address

Opening the load balancer's own AWS address over HTTPS gave a certificate name error in Chrome. This is expected. The certificate covers nuel.site and its subdomains, not the AWS address. The custom domain loaded with a valid certificate.

---

## 7. Limits and Next Steps

- Add a second NAT Gateway. Both private subnets use one in us-east-1a, so losing that zone would cut outbound access for the servers in us-east-1b.
- Replace the jump server with AWS Systems Manager Session Manager and close port 22.
- Rebuild the setup in Terraform. I created it in the AWS console, so it can't yet be recreated with one command.

---

## Repository Structure

```
.
├── README.md
├── docs/
│   ├── deployment-guide.md
│   └── images/
└── scripts/
    └── web-server-user-data.sh
```

---

## Author

Emmanuel Ibegbu
Cloud Security & DevOps Engineer
