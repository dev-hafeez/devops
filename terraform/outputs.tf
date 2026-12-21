output "app_public_ip" {
  description = "Public IP of the app/CI EC2 instance."
  value       = aws_instance.app.public_ip
}

output "monitoring_public_ip" {
  description = "Public IP of the monitoring EC2 instance (null if disabled)."
  value       = var.enable_monitoring_instance ? aws_instance.monitoring[0].public_ip : null
}

output "app_url" {
  description = "Task-manager frontend (Minikube NodePort; use :8080 instead in Docker Compose deploy mode)."
  value       = "http://${aws_instance.app.public_ip}:30080"
}

output "jenkins_url" {
  description = "Jenkins UI on the app/CI server."
  value       = "http://${aws_instance.app.public_ip}:8081"
}

output "sonarqube_url" {
  description = "SonarQube UI on the app/CI server."
  value       = "http://${aws_instance.app.public_ip}:9000"
}

output "grafana_url" {
  description = "Grafana UI on the monitoring server (null if disabled)."
  value       = var.enable_monitoring_instance ? "http://${aws_instance.monitoring[0].public_ip}:3000" : null
}

output "prometheus_url" {
  description = "Prometheus UI on the monitoring server (null if disabled)."
  value       = var.enable_monitoring_instance ? "http://${aws_instance.monitoring[0].public_ip}:9090" : null
}

output "ecr_frontend_repository_url" {
  description = "ECR repository URL for the frontend image (alternative to Docker Hub)."
  value       = aws_ecr_repository.frontend.repository_url
}

output "ecr_backend_repository_url" {
  description = "ECR repository URL for the backend image (alternative to Docker Hub)."
  value       = aws_ecr_repository.backend.repository_url
}

output "ssh_app_command" {
  description = "SSH command for the app/CI server (adjust the key path)."
  value       = "ssh -i ~/.ssh/id_ed25519 ubuntu@${aws_instance.app.public_ip}"
}

output "ssh_monitoring_command" {
  description = "SSH command for the monitoring server (null if disabled)."
  value       = var.enable_monitoring_instance ? "ssh -i ~/.ssh/id_ed25519 ubuntu@${aws_instance.monitoring[0].public_ip}" : null
}

output "ecs_cluster_name" {
  description = "ECS cluster name (null unless enable_ecs=true)."
  value       = var.enable_ecs ? aws_ecs_cluster.this[0].name : null
}
