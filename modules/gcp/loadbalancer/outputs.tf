output "address" {
  value = google_compute_global_address.this.address
}

output "url" {
  value = "http://${google_compute_global_address.this.address}"
}
