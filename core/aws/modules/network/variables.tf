# 루트에서 받는 값: 이름 접두어 (예: "doloop-dr")
# 모든 리소스 이름이 "${namespace}-<종류>-<이름>" 형식이 된다
variable "namespace" {
  type = string
}