variable "name" {
  description = "Short name used in every resource name (3-12 lowercase letters and digits)."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9]{2,11}$", var.name))
    error_message = "name must be 3-12 lowercase letters and digits, starting with a letter."
  }
}

variable "unique_suffix" {
  description = "Lowercase letters and digits appended to the names that must be unique across Azure."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9]{4,8}$", var.unique_suffix))
    error_message = "unique_suffix must be 4-8 lowercase letters and digits."
  }
}
