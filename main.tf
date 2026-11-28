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
  description = "Acceso HTTP publico y SSH restringido para AguaFix"
  vpc_id      = local.network_vpc_id

  ingress {
    description = "HTTP publico hacia la API"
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

resource "aws_s3_bucket" "photos" {
  bucket        = var.s3_bucket_name
  force_destroy = false

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-${var.environment}-photos"
  })
}

resource "aws_s3_bucket_public_access_block" "photos" {
  bucket = aws_s3_bucket.photos.id

  block_public_acls       = true
  block_public_policy     = false
  ignore_public_acls      = true
  restrict_public_buckets = false
}

resource "aws_s3_bucket_ownership_controls" "photos" {
  bucket = aws_s3_bucket.photos.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "photos" {
  bucket = aws_s3_bucket.photos.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

data "aws_iam_policy_document" "public_photo_read" {
  statement {
    sid       = "PublicReadForDemonstrationPhotos"
    effect    = "Allow"
    actions   = ["s3:GetObject"]
    resources = ["${aws_s3_bucket.photos.arn}/*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }
  }
}

resource "aws_s3_bucket_policy" "public_photo_read" {
  bucket = aws_s3_bucket.photos.id
  policy = data.aws_iam_policy_document.public_photo_read.json

  depends_on = [aws_s3_bucket_public_access_block.photos]
}

data "aws_iam_policy_document" "ec2_assume_role" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "ec2_api" {
  name               = "${var.project_name}-${var.environment}-ec2-api"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume_role.json

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-${var.environment}-ec2-api"
  })
}

data "aws_iam_policy_document" "api_s3_access" {
  statement {
    sid = "ReadAndWritePhotoObjects"

    actions = [
      "s3:GetObject",
      "s3:PutObject",
    ]

    resources = ["${aws_s3_bucket.photos.arn}/*"]
  }
}

resource "aws_iam_role_policy" "api_s3_access" {
  name   = "${var.project_name}-${var.environment}-photos-access"
  role   = aws_iam_role.ec2_api.id
  policy = data.aws_iam_policy_document.api_s3_access.json
}

resource "aws_iam_instance_profile" "api" {
  name = "${var.project_name}-${var.environment}-api"
  role = aws_iam_role.ec2_api.name
}

resource "aws_instance" "api" {
  ami                         = data.aws_ami.ubuntu_2204.id
  instance_type               = var.ec2_instance_type
  subnet_id                   = local.network_subnet_id
  vpc_security_group_ids      = [aws_security_group.api.id]
  key_name                    = aws_key_pair.api.key_name
  iam_instance_profile        = aws_iam_instance_profile.api.name
  associate_public_ip_address = true
  user_data = templatefile("${path.module}/user_data.sh.tftpl", {
    api_image                = var.api_image
    api_healthcheck_url      = var.api_healthcheck_url
    aws_region               = var.aws_region
    deploy_ssh_public_key    = var.deploy_ssh_public_key
    noip_hostname            = var.noip_hostname
    postgres_image           = var.postgres_image
    secure_deployment_common = file("${path.module}/scripts/secure-deployment-common.sh")
    s3_bucket_name           = var.s3_bucket_name
  })

  root_block_device {
    encrypted   = true
    volume_type = "gp3"
    volume_size = var.root_volume_size
  }

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 2
  }

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-${var.environment}-api"
  })
}
