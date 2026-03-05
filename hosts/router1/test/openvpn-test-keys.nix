# OpenVPN test keys - REMOVED FOR PUBLIC REPOSITORY
# Regenerate with easy-rsa or openssl for testing purposes.
#
# This file must export the following structure for tests to work:
{
  ca = {
    cert = ''
      GENERATE_ME: PEM-encoded CA certificate
    '';
    key = ''
      GENERATE_ME: PEM-encoded CA private key
    '';
  };

  server = {
    cert = ''
      GENERATE_ME: PEM-encoded server certificate
    '';
    key = ''
      GENERATE_ME: PEM-encoded server private key
    '';
  };

  dh = ''
    GENERATE_ME: PEM-encoded DH parameters (openssl dhparam 2048)
  '';
}
