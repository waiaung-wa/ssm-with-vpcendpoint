output "vpc_id" {
  value = aws_vpc.main.id
}

output "instance_id" {
  value = aws_instance.ec2.id
}

output "instance_private_ip" {
  value = aws_instance.ec2.private_ip
}

output "vpce_ssm_id" {
  value = aws_vpc_endpoint.ssm.id
}

output "vpce_ssmmessages_id" {
  value = aws_vpc_endpoint.ssmmessages.id
}

output "vpce_ec2messages_id" {
  value = aws_vpc_endpoint.ec2messages.id
}

output "start_session" {
  value = "aws ssm start-session --target ${aws_instance.ec2.id} --region ${var.region}"
}