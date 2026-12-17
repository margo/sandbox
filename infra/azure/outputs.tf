output "resource_group_name" {
  description = "Resource group holding the environment."
  value       = azurerm_resource_group.this.name
}

output "bastion_name" {
  description = "Open this Bastion in the Azure portal to reach the VMs."
  value       = azurerm_bastion_host.this.name
}

output "wfm_private_ip" {
  description = "Private IP of the WFM VM."
  value       = azurerm_network_interface.wfm.private_ip_address
}

output "device_private_ip" {
  description = "Private IP of the Device VM."
  value       = azurerm_network_interface.device.private_ip_address
}

output "windows_private_ip" {
  description = "Private IP of the Windows VM."
  value       = azurerm_network_interface.mgmt.private_ip_address
}

output "nat_gateway_public_ip" {
  description = "Outbound IP of the WFM and Device VMs (useful for allow-lists)."
  value       = azurerm_public_ip.nat.ip_address
}

output "linux_admin_username" {
  description = "Admin user of the WFM and Device VMs (SSH key login)."
  value       = var.admin_username
}

output "windows_admin_username" {
  description = "Admin user of the Windows VM."
  value       = var.windows_admin_username
}

output "windows_admin_password" {
  description = "Admin password of the Windows VM. Show with: terraform output -raw windows_admin_password"
  value       = random_password.windows.result
  sensitive   = true
}
