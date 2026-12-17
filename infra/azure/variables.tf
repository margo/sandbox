############################
# General
############################

variable "subscription_id" {
  description = "Azure subscription ID. Leave null to use ARM_SUBSCRIPTION_ID or the active `az login` subscription."
  type        = string
  default     = null
}

variable "location" {
  description = "Azure region for all resources."
  type        = string
  default     = "westeurope"
}

variable "resource_group_name" {
  description = "Resource group that holds the whole environment. `terraform destroy` removes it with everything inside."
  type        = string
  default     = "rg-margo-sandbox"
}

variable "name_prefix" {
  description = "Prefix used in the names of all resources."
  type        = string
  default     = "margo-sbx"
}

variable "tags" {
  description = "Tags applied to every resource."
  type        = map(string)
  default = {
    project = "margo-sandbox"
    managed = "terraform"
  }
}

############################
# Network
############################

variable "vnet_address_space" {
  description = "Address space of the virtual network."
  type        = string
  default     = "10.0.0.0/16"
}

variable "bastion_subnet_prefix" {
  description = "AzureBastionSubnet range. Azure requires /26 or larger."
  type        = string
  default     = "10.0.1.0/26"
}

variable "wfm_subnet_prefix" {
  description = "Subnet for the WFM VM."
  type        = string
  default     = "10.0.2.0/24"
}

variable "mgmt_subnet_prefix" {
  description = "Subnet for the Windows (RDP/browser) VM. Has no internet access."
  type        = string
  default     = "10.0.3.0/24"
}

variable "device_subnet_prefix" {
  description = "Subnet for the Device VM."
  type        = string
  default     = "10.0.4.0/24"
}

variable "wfm_private_ip" {
  description = "Fixed private IP of the WFM VM (must be inside wfm_subnet_prefix, not .0-.3)."
  type        = string
  default     = "10.0.2.10"
}

variable "mgmt_private_ip" {
  description = "Fixed private IP of the Windows VM (must be inside mgmt_subnet_prefix, not .0-.3)."
  type        = string
  default     = "10.0.3.10"
}

variable "device_private_ip" {
  description = "Fixed private IP of the Device VM (must be inside device_subnet_prefix, not .0-.3)."
  type        = string
  default     = "10.0.4.10"
}

variable "bastion_sku" {
  description = "Azure Bastion SKU. Basic is enough for browser-based RDP/SSH from the Azure portal."
  type        = string
  default     = "Basic"

  validation {
    condition     = contains(["Basic", "Standard"], var.bastion_sku)
    error_message = "bastion_sku must be Basic or Standard."
  }
}

############################
# Ports (see infra/azure/README.md)
############################

variable "mis_port" {
  description = "Host port on which MIS is served (EXPOSED_MIS_PORT in scripts/mis.env)."
  type        = number
  default     = 9443
}

############################
# Virtual machines
############################

variable "wfm_vm_size" {
  description = "Size of the WFM VM (Symphony, Harbor, observability stack)."
  type        = string
  default     = "Standard_B2ms"
}

variable "device_vm_size" {
  description = "Size of the Device VM."
  type        = string
  default     = "Standard_B4ms"
}

variable "windows_vm_size" {
  description = "Size of the Windows VM (only used as a browser)."
  type        = string
  default     = "Standard_B2s"
}

variable "wfm_os_disk_size_gb" {
  description = "OS disk size of the WFM VM in GB."
  type        = number
  default     = 50
}

variable "device_os_disk_size_gb" {
  description = "OS disk size of the Device VM in GB. The Ubuntu image needs at least 30."
  type        = number
  default     = 64
}

variable "windows_os_disk_size_gb" {
  description = "OS disk size of the Windows VM in GB. The small-disk image needs at least 32."
  type        = number
  default     = 32
}

variable "os_disk_type" {
  description = "Storage type of the OS disks. StandardSSD_LRS is cheaper than Premium_LRS and enough for a dev environment."
  type        = string
  default     = "StandardSSD_LRS"
}

variable "windows_image_sku" {
  description = "Windows Server 2022 image SKU. The small-disk image keeps the OS disk small."
  type        = string
  default     = "2022-datacenter-smalldisk-g2"
}

variable "admin_username" {
  description = "Admin user of the Linux VMs (WFM and Device). Password login is disabled; SSH key only."
  type        = string
  default     = "azureuser"
}

variable "ssh_public_key" {
  description = "SSH public key (contents, e.g. of ~/.ssh/id_rsa.pub) installed on the Linux VMs."
  type        = string
}

variable "windows_admin_username" {
  description = "Admin user of the Windows VM. Azure rejects names such as Administrator or admin."
  type        = string
  default     = "winadmin"
}
