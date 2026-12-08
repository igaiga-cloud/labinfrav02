variable "vpc_id" {
  type = string
}

variable "subnet_ids" {
  type = list(string)
}

variable "exposure_cidr" {
  type = string
}

variable "instance_class" {
  type    = string
  default = "db.t4g.micro"
}
