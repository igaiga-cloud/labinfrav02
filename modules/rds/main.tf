# =============================================================================
# パブリックアクセス可能な RDS（IOM: RDS instance configured for public access）
#  意図的な設定不備:
#   - publicly_accessible = true + パブリックサブネット + 3306 を exposure_cidr に公開
#   - 保存時暗号化なし / 自動バックアップなし / 削除保護なし
#   - 既定の管理者ユーザー名 "admin"
#  destroy で確実に消えるよう、最終スナップショットと自動バックアップは残さない
# =============================================================================

resource "random_password" "db" {
  length           = 20
  special          = true
  override_special = "!#%*-_"
}

resource "aws_db_subnet_group" "public" {
  name       = "cs-vuln-public-db-subnets"
  subnet_ids = var.subnet_ids

  tags = {
    Name = "CS-Vuln-Public-DB-Subnets"
  }
}

resource "aws_security_group" "rds" {
  name        = "cs-vuln-public-rds-sg"
  description = "Intentionally exposed RDS SG for CS vuln demo"
  vpc_id      = var.vpc_id

  ingress {
    description = "MySQL from anywhere (intentional misconfiguration)"
    from_port   = 3306
    to_port     = 3306
    protocol    = "tcp"
    cidr_blocks = [var.exposure_cidr]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "CS-Vuln-Public-RDS-SG"
  }
}

resource "aws_db_instance" "public" {
  identifier     = "cs-vuln-public-db"
  engine         = "mysql"
  engine_version = "8.0"
  instance_class = var.instance_class

  allocated_storage = 20
  storage_type      = "gp3"
  storage_encrypted = false

  db_name  = "customers"
  username = "admin"
  password = random_password.db.result

  db_subnet_group_name   = aws_db_subnet_group.public.name
  vpc_security_group_ids = [aws_security_group.rds.id]
  publicly_accessible    = true
  multi_az               = false

  backup_retention_period  = 0
  skip_final_snapshot      = true
  delete_automated_backups = true
  deletion_protection      = false
  apply_immediately        = true

  tags = {
    Name = "CS-Vuln-Public-DB"
  }
}
