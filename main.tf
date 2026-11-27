locals {
  common_tags = {
    Project     = var.project_name
    Environment = var.environment
    ManagedBy   = "Terraform"
  }

  network_vpc_id    = var.vpc_id != null ? var.vpc_id : data.aws_vpc.default[0].id
  network_subnet_id = var.public_subnet_id != null ? var.public_subnet_id : data.aws_subnet.default_public[0].id
}

# Cuando no se proporcionan IDs, esta configuración depende de que la cuenta
# tenga una VPC y subred predeterminadas en la zona configurada.
data "aws_vpc" "default" {
  count = var.vpc_id == null ? 1 : 0

  default = true
}

data "aws_subnet" "default_public" {
  count = var.public_subnet_id == null ? 1 : 0

  availability_zone = var.availability_zone
  default_for_az    = true
  vpc_id            = local.network_vpc_id
}

# Canonical publica oficialmente Ubuntu 22.04 LTS bajo esta cuenta de AWS.
data "aws_ami" "ubuntu_2204" {
  most_recent = true
  owners      = ["099720109477"]

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd/ubuntu-jammy-22.04-amd64-server-*"]
  }

  filter {
    name   = "architecture"
    values = ["x86_64"]
  }

  filter {
    name   = "state"
    values = ["available"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

resource "aws_security_group" "api" {
  name_prefix = "${var.project_name}-${var.environment}-api-"
  description = "Acceso HTTP público y SSH restringido para AguaFix"
  vpc_id      = local.network_vpc_id

  ingress {
    description = "HTTP público hacia la API"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "SSH solo desde el CIDR autorizado"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.ssh_allowed_cidr]
  }

  egress {
    description = "Salida necesaria para actualizaciones y servicios externos"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-${var.environment}-api-sg"
  })
}

resource "aws_key_pair" "api" {
  key_name   = var.key_pair_name
  public_key = var.ssh_public_key

  tags = merge(local.common_tags, {
    Name = var.key_pair_name
  })
}

resource "aws_instance" "api" {
  ami                         = data.aws_ami.ubuntu_2204.id
  instance_type               = var.ec2_instance_type
  subnet_id                   = local.network_subnet_id
  vpc_security_group_ids      = [aws_security_group.api.id]
  key_name                    = aws_key_pair.api.key_name
  associate_public_ip_address = true

  root_block_device {
    encrypted   = true
    volume_type = "gp3"
    volume_size = var.root_volume_size
  }

  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "required"
  }

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-${var.environment}-api"
  })
}
