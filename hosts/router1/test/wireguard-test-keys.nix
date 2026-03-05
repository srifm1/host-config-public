# WireGuard test keys - REMOVED FOR PUBLIC REPOSITORY
# Regenerate with: wg genkey | tee private | wg pubkey > public
#
# This file must export the following structure for tests to work:
{
  router = {
    p2s = {
      privateKey = "GENERATE_ME";
      publicKey = "GENERATE_ME";
    };
    s2s = {
      privateKey = "GENERATE_ME";
      publicKey = "GENERATE_ME";
    };
  };

  p2sClient = {
    privateKey = "GENERATE_ME";
    publicKey = "GENERATE_ME";
  };

  s2sPeer = {
    privateKey = "GENERATE_ME";
    publicKey = "GENERATE_ME";
  };
}
