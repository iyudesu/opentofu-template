output "address" {
  value = try(tencentcloud_clb_instance.this.clb_vips[0], null)
}

output "url" {
  value = "http://${try(tencentcloud_clb_instance.this.clb_vips[0], "")}"
}
