# Adding variable name `admin_ip`
# Since terraform can read all of those files that end with .tf in same root
variable "admin_ip" {
  description = "Public IP (CIDR) allowed to reach SSH and the kubernetes API"
  type = string
  # Default dont include because we want this variable to be strict which mean if terraform doesnot send the variable its will return a question and avoid using wrong variable
}