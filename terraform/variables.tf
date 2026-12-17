variable "region" {
  description = "Região da AWS onde a VM vai ser criada"
  type        = string
  default     = "us-east-1"
}

variable "instance_type" {
  description = "Tamanho da VM"
  type        = string
  default     = "t3.micro"
}

variable "public_key_path" {
  description = "Caminho da chave pública SSH usada no deploy"
  type        = string
  default     = "~/.ssh/ci-cd01-deploy.pub"
}
