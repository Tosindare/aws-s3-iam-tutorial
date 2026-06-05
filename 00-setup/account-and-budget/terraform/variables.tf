variable "aws_region" {
  description = "AWS region for the budget (budgets are global but the provider needs a region)"
  type        = string
  default     = "us-east-1"
}

variable "alert_email" {
  description = "Email address to receive budget alerts"
  type        = string
}

variable "budget_limit" {
  description = "Monthly budget limit in USD"
  type        = string
  default     = "10"
}
