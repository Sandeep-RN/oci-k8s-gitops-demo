# Offline tests for the checked k3s installer (#286). Same mocking as
# ssh_allowed_cidr.tftest.hcl: nothing touches OCI, every value is fake.

mock_provider "oci" {
  mock_data "oci_identity_availability_domains" {
    defaults = {
      availability_domains = [{ name = "fake-AD-1" }]
    }
  }

  mock_data "oci_core_images" {
    defaults = {
      images = [{ id = "ocid1.image.oc1..fake" }]
    }
  }
}

variables {
  tenancy_ocid     = "ocid1.tenancy.oc1..fake"
  compartment_ocid = "ocid1.compartment.oc1..fake"
  region           = "fake-region-1"
  ssh_public_key   = "ssh-ed25519 AAAAfake test@example.invalid"
  ssh_allowed_cidr = "203.0.113.10/32"
}

run "downloads_the_tagged_installer_and_checks_it_before_running" {
  command = plan

  variables {
    k3s_version          = "v1.2.3+k3s4"
    k3s_installer_sha256 = "0000000000000000000000000000000000000000000000000000000000000000"
  }

  assert {
    condition     = strcontains(local.cloud_init, "'https://raw.githubusercontent.com/k3s-io/k3s/v1.2.3%2Bk3s4/install.sh'")
    error_message = "The installer must come from the release tag, with + encoded."
  }

  # Exactly one check line, and it comes before the line that runs the file.
  assert {
    condition     = length(split("| sha256sum -c -", split("sh \"$installer\" server", local.cloud_init)[0])) == 2
    error_message = "The checksum must be verified before the installer runs."
  }

  assert {
    condition     = strcontains(local.cloud_init, "0000000000000000000000000000000000000000000000000000000000000000  $installer")
    error_message = "The configured sha256 must be the one checked."
  }

  assert {
    condition     = !strcontains(local.cloud_init, "curl -sfL https://get.k3s.io")
    error_message = "Nothing may be piped from get.k3s.io into a shell."
  }

  assert {
    condition     = yamldecode(local.cloud_init).write_files[1].path == "/usr/local/sbin/bootstrap-node.sh"
    error_message = "The rebuild runbook reads write_files[1] as the bootstrap script."
  }
}

run "rejects_a_version_that_could_break_out_of_the_script" {
  command = plan

  variables {
    k3s_version = "v1.36.5+k3s1'; id; '"
  }

  expect_failures = [var.k3s_version]
}

run "rejects_a_short_checksum" {
  command = plan

  variables {
    k3s_installer_sha256 = "abc123"
  }

  expect_failures = [var.k3s_installer_sha256]
}
