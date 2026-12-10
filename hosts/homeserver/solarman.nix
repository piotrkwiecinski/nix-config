{
  home-assistant,
  buildHomeAssistantComponent,
  fetchFromGitHub,
}:
buildHomeAssistantComponent rec {
  owner = "davidrapan";
  domain = "solarman";
  version = "25.08.16";
  src = fetchFromGitHub {
    owner = "davidrapan";
    repo = "ha-solarman";
    tag = "v${version}";
    hash = "sha256-SsUObH3g3i9xQ4JvRDcCm1Fg2giH+MN3rC3NMPYO5m0=";
  };
  propagatedBuildInputs = with home-assistant.python3Packages; [
    aiofiles
  ];
  # Skip manifest requirements check — bundled pysolarman is vendored in-tree,
  # and propcache/aiohttp/pyyaml are already provided by Home Assistant core.
  # buildHomeAssistantComponent runs manifestCheckPhase regardless of doCheck;
  # dontCheckManifest is the knob that actually disables it.
  dontCheckManifest = true;
  doCheck = false;
}
