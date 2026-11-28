output "public_ip" {
  description = "Dirección IPv4 pública de la instancia EC2."
  value       = aws_instance.api.public_ip
}

output "noip_url" {
  description = "URL HTTP prevista para acceder a la API mediante No-IP."
  value       = "http://${var.noip_hostname}"
}

output "ssh_command" {
  description = "Comando SSH de referencia; sustituye la ruta por tu llave privada local."
  value       = "ssh -i /ruta/a/tu/llave-privada ubuntu@${aws_instance.api.public_ip}"
}

output "s3_bucket_name" {
  description = "Nombre del bucket S3 con lectura pública limitada a fotografías ficticias de demostración."
  value       = aws_s3_bucket.photos.bucket
}
