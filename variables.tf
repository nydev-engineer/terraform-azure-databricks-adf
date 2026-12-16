variable "subscription_id" { type = string }
variable "project"  { type = string, default = "datapipe" }
variable "env"      { type = string, default = "dev" }
variable "location" { type = string, default = "westeurope" }
variable "source_api_key" {
  type      = string
  sensitive = true
}
