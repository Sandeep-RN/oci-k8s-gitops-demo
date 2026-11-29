# The first four come from terraform.tfvars (git-ignored); see example.tfvars.
# scripts/bootstrap-state.sh writes tenancy_ocid, compartment_ocid, region and
# oci_profile there; ssh_allowed_cidr and ssh_public_key are added by hand.

variable "tenancy_ocid" {
  description = "Tenancy OCID (used to look up the availability domain)."
  type        = string
}

variable "compartment_ocid" {
  description = "Project compartment created by scripts/bootstrap-state.sh."
  type        = string
}

variable "region" {
  description = "Home region. Always Free resources must live here."
  type        = string
}

variable "oci_profile" {
  description = "OCI CLI config profile holding the session token."
  type        = string
  default     = "oke-demo"
}

variable "ssh_allowed_cidr" {
  description = "CIDR allowed to reach SSH (your public IP as /32). Update it if your IP changes (ADR 0010)."
  type        = string

  # SSH is the only admin path to the node, so a wide range must fail at plan
  # time. cidrhost() rejects malformed input (bad octets, IPv6 is excluded by
  # the regex); the regex then requires four dotted octets and a prefix of
  # /24 to /32. A regex rather than tonumber(split(...)): && does not
  # short-circuit in Terraform, so tonumber() on garbage would raise an error
  # instead of failing validation cleanly.
  validation {
    condition = (
      can(cidrhost(var.ssh_allowed_cidr, 0)) &&
      can(regex("^[0-9]{1,3}(\\.[0-9]{1,3}){3}/(2[4-9]|3[0-2])$", var.ssh_allowed_cidr))
    )
    error_message = "ssh_allowed_cidr must be an IPv4 CIDR with a prefix of /24 to /32 (ADR 0010), for example 203.0.113.10/32. Use your own public IP as /32; a wider range opens SSH to others."
  }
}

variable "web_allowed_cidr" {
  description = "CIDR allowed to reach 80/443 on the node (ADR 0022). Public by default; narrow it to your /32 for a private test window before DNS points here."
  type        = string
  default     = "0.0.0.0/0"

  validation {
    condition     = can(cidrhost(var.web_allowed_cidr, 0))
    error_message = "web_allowed_cidr must be a valid IPv4 CIDR, e.g. 0.0.0.0/0 or 203.0.113.10/32."
  }
}

variable "ssh_public_key" {
  description = "Public half of the key used to log in as the default ubuntu user. The private key never goes in the repo."
  type        = string

  validation {
    condition     = can(regex("^(ssh-ed25519|ssh-rsa|ecdsa-sha2-nistp[0-9]+) ", var.ssh_public_key))
    error_message = "ssh_public_key must be an OpenSSH public key line (ssh-ed25519 ...)."
  }
}

variable "shape" {
  description = "Instance shape. Always Free A1 only (ADR 0001)."
  type        = string
  default     = "VM.Standard.A1.Flex"

  validation {
    condition     = var.shape == "VM.Standard.A1.Flex"
    error_message = "This root only creates the Always Free A1 node (ADR 0001)."
  }
}

# Guardrail (ADR 0001): the Always Free allowance is 2 OCPU / 12 GB of A1 in
# total. Holding more when the trial ends disables and later deletes ALL A1
# instances, so a typo here must fail at plan time, not at trial end.
variable "node_ocpus" {
  description = "OCPUs for the node. Always Free maximum is 2."
  type        = number
  default     = 2

  validation {
    condition     = var.node_ocpus >= 1 && var.node_ocpus <= 2
    error_message = "node_ocpus must be 1-2: the Always Free A1 allowance is 2 OCPU in total (ADR 0001)."
  }
}

variable "node_memory_gbs" {
  description = "Memory (GB) for the node. Always Free maximum is 12."
  type        = number
  default     = 12

  validation {
    condition     = var.node_memory_gbs >= 1 && var.node_memory_gbs <= 12
    error_message = "node_memory_gbs must be 1-12: the Always Free A1 allowance is 12 GB in total (ADR 0001)."
  }
}

variable "boot_volume_gbs" {
  description = "Boot volume size (47 GB is the minimum; 200 GB total is Always Free across all volumes)."
  type        = number
  default     = 50

  validation {
    condition     = var.boot_volume_gbs >= 47 && var.boot_volume_gbs <= 100
    error_message = "boot_volume_gbs must be 47-100 to leave room in the 200 GB Always Free volume allowance."
  }
}

variable "k3s_version" {
  description = "Pinned k3s release so a rebuild produces the same cluster (ADR 0001)."
  type        = string
  default     = "v1.36.5+k3s1"

  # The value is placed in a URL and in a shell script run as root.
  validation {
    condition     = can(regex("^v[0-9]+\\.[0-9]+\\.[0-9]+\\+k3s[0-9]+$", var.k3s_version))
    error_message = "k3s_version must look like v1.36.5+k3s1."
  }
}

# Change this together with k3s_version. Get the value from the new tag:
#   curl -fsSL https://raw.githubusercontent.com/k3s-io/k3s/v<x.y.z>%2Bk3s<n>/install.sh | sha256sum
# Read the diff of install.sh against the old tag before accepting it. If only
# the version changes, a rebuild either runs the same installer or stops.
variable "k3s_installer_sha256" {
  description = "sha256 of install.sh at the k3s_version release tag; cloud-init refuses to run anything else (#286)."
  type        = string
  default     = "46177d4c99440b4c0311b67233823a8e8a2fc09693f6c89af1a7161e152fbfad"

  validation {
    condition     = can(regex("^[0-9a-f]{64}$", var.k3s_installer_sha256))
    error_message = "k3s_installer_sha256 must be 64 lowercase hex characters."
  }
}

variable "vcn_cidr" {
  description = "VCN address space. (The retired OKE target used 10.20.0.0/16.)"
  type        = string
  default     = "10.30.0.0/16"
}
