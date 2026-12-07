variable "series" {
  type        = number
  description = "How far to build the estate: 1 to 9. A resource exists only when series is at or past the series that introduces it."
  validation {
    condition     = var.series >= 1 && var.series <= 9
    error_message = "series must be from 1 to 9."
  }
}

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
  default     = "your-user-name"
  description = "Your user name, for the owner tag"
}

variable "admin_cidrs" {
  type        = list(string)
  description = "Public addresses (as /32) allowed to reach the bastion and the web servers over SSH and ping. Use your own."
}

variable "image_name" {
  type        = string
  default     = "ibm-ubuntu-26-04-1-minimal-amd64-2"
  description = "Operating system image for the servers"
}

variable "ssh_key_name" {
  type        = string
  default     = "vpct-lab-key"
  description = "Name of an existing SSH key in the region"
}

variable "recovery_region" {
  type    = string
  default = "us-south"
}

variable "fgt_ssh_private_key_file" {
  type        = string
  default     = ""
  description = "Private key of the SSH key the firewalls trust. Needed from series 8, to configure them."
}

variable "fgt_plan_crn" {
  type        = string
  default     = ""
  description = "CRN of the licence plan for the FortiGate tile (chapter 88). Empty keeps the tile's default, which is 8 vCPU UTP. The 2 vCPU ATP plan is the smallest."
}
