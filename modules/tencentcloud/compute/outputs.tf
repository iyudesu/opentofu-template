output "instance_ids" {
  value = tencentcloud_instance.this[*].id
}

output "private_ips" {
  value = tencentcloud_instance.this[*].private_ip
}

output "security_group_id" {
  value = tencentcloud_security_group.vm.id
}
