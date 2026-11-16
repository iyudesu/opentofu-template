output "instance_ids" {
  value = google_compute_instance.this[*].instance_id
}

output "private_ips" {
  value = google_compute_instance.this[*].network_interface[0].network_ip
}

output "instance_groups" {
  description = "One unmanaged instance group per zone that has VMs."
  value       = [for g in google_compute_instance_group.this : g.self_link]
}

output "group_count" {
  description = "Number of instance groups (known at plan time)."
  value       = length(local.group_zones)
}
