variable "region" {
  type    = string
  default = "us-east"
}

variable "resource_group" {
  type    = string
  default = "vpct-lab"
}

variable "owner" {
  type        = string
  description = "Your IBM Cloud user name, for the owner tag"
}
