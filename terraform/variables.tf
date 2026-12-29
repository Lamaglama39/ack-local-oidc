variable "region" {
  description = "AWS region for the OIDC bucket."
  type        = string
  default     = "ap-northeast-1"
}

variable "project" {
  description = "Prefix for resource names and the Project tag."
  type        = string
  default     = "ack-local"
}

variable "ack_namespace" {
  description = "Kubernetes namespace where the ACK controller runs."
  type        = string
  default     = "ack-system"
}

variable "ack_service_account" {
  description = "Kubernetes ServiceAccount name of the ACK controller."
  type        = string
  default     = "ack-s3-controller"
}

variable "managed_bucket_prefix" {
  description = "Name prefix of S3 buckets that the ACK controller is allowed to manage."
  type        = string
  default     = "ack-local-demo-"
}
