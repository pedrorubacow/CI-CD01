output "public_ip" {
  description = "IP público da VM, vai no secret EC2_HOST"
  value       = aws_instance.app.public_ip
}

output "url" {
  description = "Endereço da API"
  value       = "http://${aws_instance.app.public_ip}/version"
}
