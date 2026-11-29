variable "aws_region" {
  description = "AWS region to deploy into"
  type        = string
  default     = "ap-south-2"
}

variable "aws_profile" {
  description = "AWS CLI profile used locally (null in CI)"
  type        = string
  default     = null
}

variable "project_name" {
  description = "Name prefix for resources"
  type        = string
  default     = "dockerized-app"
}

variable "vpc_cidr" {
  description = "CIDR block for the VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "public_subnet_cidr" {
  description = "CIDR block for the public subnet"
  type        = string
  default     = "10.0.1.0/24"
}
variable "instance_type" {
  description = "EC2 instance type"
  type        = string
  default     = "t3.micro"
}
variable "github_repo" {
  description = "GitHub repo allowed to assume the deploy role (owner/name)"
  type        = string
  default     = "hemanth2k5-png/dockerized-app-aws-terraform-cicd"
}