output "name" {
  value = tencentcloud_kubernetes_cluster.this.cluster_name
}

output "id" {
  value = tencentcloud_kubernetes_cluster.this.id
}

output "endpoint" {
  value = local.public_endpoint ? tencentcloud_kubernetes_cluster_endpoint.this.cluster_external_endpoint : tencentcloud_kubernetes_cluster_endpoint.this.pgw_endpoint
}

output "kubeconfig_command" {
  value = "tccli tke DescribeClusterKubeconfig --region ${var.region} --ClusterId ${tencentcloud_kubernetes_cluster.this.id} --IsExtranet ${local.public_endpoint} | jq -r .Kubeconfig > ~/.kube/${var.name}.yaml"
}
