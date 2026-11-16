output "network_id" {
  value = google_compute_network.this.id
}

output "network_self_link" {
  value = google_compute_network.this.self_link
}

output "cidr" {
  value = var.cidr
}

output "private_subnet_id" {
  value = google_compute_subnetwork.private.id
}

output "private_subnet_self_link" {
  value = google_compute_subnetwork.private.self_link
}

output "pods_range_name" {
  value = "pods"
}

output "services_range_name" {
  value = "services"
}

output "psa_cidr" {
  description = "Range reserved for Cloud SQL private service access."
  value       = local.psa_cidr
}
