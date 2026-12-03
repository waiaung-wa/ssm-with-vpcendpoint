# SSM with VPC Endpoint (No Internet)

Get a root shell on a private EC2 instance using AWS Systems Manager Session Manager —
with **no internet access, no NAT gateway, no SSH key, no public IP, and no inbound rules**.
The SSM agent reaches AWS through three **interface VPC endpoints (PrivateLink)**,
so traffic never leaves the AWS network.

- Region: `eu-west-1` (Ireland)
- Resources: 15
- Tool: Terraform

## Architecture

```
VPC wai-vpc (192.168.0.0/16)   <- no internet gateway, no NAT
│
└── wai-private-subnet (192.168.2.0/24)
      │
      ├── wai-ec2 ──443──► wai-vpce-ssm          (ENI 192.168.2.x) ─┐
      │           ──443──► wai-vpce-ssmmessages  (ENI 192.168.2.x) ─┼─► AWS SSM
      │           ──443──► wai-vpce-ec2messages  (ENI 192.168.2.x) ─┘  (PrivateLink)
      │
      └── ✗ Internet (no route)
```

## Resources

| Resource | Name |
|---|---|
| VPC | wai-vpc (192.168.0.0/16) |
| Private subnet | wai-private-subnet (192.168.2.0/24) |
| Route table | wai-private-rt (local route only) |
| IAM role + instance profile | wai-ssm-role, wai-ssm-instance-profile |
| Endpoint security group | wai-vpce-sg (inbound TCP 443 from VPC CIDR) |
| EC2 security group | wai-ec2-sg (no inbound, outbound TCP 443 to wai-vpce-sg only) |
| Interface endpoints | ssm, ssmmessages, ec2messages (private DNS enabled) |
| EC2 | wai-ec2 (Ubuntu 22.04, t3.micro) |

## What each endpoint does

| Endpoint | Purpose |
|---|---|
| `ssm` | Agent registration and status (`PingStatus: Online`) |
| `ssmmessages` | Session Manager shell channel (websocket) |
| `ec2messages` | Receiving commands from SSM |

## Prerequisites

- Terraform >= 1.5
- AWS CLI v2 with credentials configured
- Session Manager plugin for the AWS CLI

## Deploy

```
terraform init
terraform plan
terraform apply
```

## Connect

Wait until the agent registers (`PingStatus: Online`):

```
aws ssm describe-instance-information --region eu-west-1
```

Start a session:

```
terraform output start_session
```

## Verify (inside the session)

```
hostname -I                                    # 192.168.2.x
ping -c2 -W2 8.8.8.8                           # fails - no internet
curl -m 5 ifconfig.me                          # times out - no internet
nslookup ssm.eu-west-1.amazonaws.com           # private IP (endpoint ENI)
nslookup ssmmessages.eu-west-1.amazonaws.com   # private IP (endpoint ENI)
nslookup s3.eu-west-1.amazonaws.com            # public IP (no S3 endpoint)
sudo -i                                        # root shell
```

## My results

| Check | Result |
|---|---|
| `ping 8.8.8.8` | 100% packet loss |
| `curl ifconfig.me` | Connection timed out |
| `ssm.eu-west-1.amazonaws.com` | 192.168.2.29 |
| `ssmmessages.eu-west-1.amazonaws.com` | 192.168.2.237 |
| `ec2messages.eu-west-1.amazonaws.com` | 192.168.2.135 |
| `s3.eu-west-1.amazonaws.com` | Public IPs (3.5.x.x) |

## Clean up

Interface endpoints are billed hourly. Destroy when finished:

```
terraform destroy
```

## Learned

- `private_dns_enabled = true` makes the normal public service name resolve to the endpoint's private IP inside the VPC. It requires `enable_dns_support` and `enable_dns_hostnames` on the VPC.
- Interface endpoints create ENIs in the subnet, so no route table entry is needed (unlike gateway endpoints).
- The EC2 security group allows only outbound TCP 443 to the endpoint security group (least privilege) using `referenced_security_group_id`.
- Security groups do not filter traffic to the Amazon-provided DNS server, so no DNS rule is needed.
- `PingStatus: Online` does not guarantee a session will open. `Online` uses the `ssm` endpoint, but sessions need a separate control channel through `ssmmessages`, which may take an extra minute or two after first boot (`TargetNotConnected` until then).

## Comparison with the NAT version

| Check | NAT version | This (VPC endpoint) |
|---|---|---|
| Internet | Yes (outbound) | No |
| `ssm.eu-west-1...` resolves to | Public IP | Private IP |
| SSM session | Works | Works |

See also: [ssm-without-vpcendpoint](https://github.com/waiaung-wa/ssm-without-vpcendpoint)

