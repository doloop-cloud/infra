variable "namespace" {               # 네임스페이스 : 모듈이 생성하는 리소스의 이름에 접두사로 붙일 문자열을 지정하기 위해 변수로 받는다.
    type = string
}

variable "resource_group_name" {          # 리소스 그룹 이름 : 모듈 외부(루트)에서 생성된 리소스 그룹 안에 리소스를 만들기 위해 변수로 받는다.
    type = string
}

variable "location" {                # 위치 : 모듈이 생성하는 리소스의 Azure 지역을 지정하기 위해 변수로 받는다.
    type = string
}

variable "tags" {
    type = map(string)               # "키와 값이 모두 문자열인 묶음을 받는다"는 뜻이다. map은 키-값 묶음, string은 값이 모두 문자열이라는 뜻
    # default = {}
}