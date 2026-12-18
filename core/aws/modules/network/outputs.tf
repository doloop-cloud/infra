output "vpc" {
  value = {
    id   = aws_vpc.this.id
    name = aws_vpc.this.tags["Name"]
    cidr = aws_vpc.this.cidr_block
  }
}
