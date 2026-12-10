{
  home-assistant,
  buildHomeAssistantComponent,
  fetchFromGitHub,
}:
let
  inherit (home-assistant) python3Packages;
  bluetti-bt-lib = python3Packages.buildPythonPackage rec {
    pname = "bluetti-bt-lib";
    version = "0.1.6";
    pyproject = true;
    src = fetchFromGitHub {
      owner = "Patrick762";
      repo = "bluetti-bt-lib";
      tag = version;
      hash = "sha256-2+/d3Rb1icVMsTCrtWqtk9WBBe8/82r05It2RxaeVSY=";
    };
    env.LIB_VERSION = version;
    build-system = with python3Packages; [ setuptools ];
    dependencies = with python3Packages; [
      bleak
      bleak-retry-connector
      crcmod
      cryptography
      async-timeout
      pyasn1
    ];
    doCheck = false;
    dontCheckRuntimeDeps = true;
  };
in
buildHomeAssistantComponent rec {
  owner = "Patrick762";
  domain = "bluetti_bt";
  version = "0.2.1";
  src = fetchFromGitHub {
    owner = "Patrick762";
    repo = "hassio-bluetti-bt";
    tag = version;
    hash = "sha256-1qWn+KuQY8SRNemOSVqur2JNg6K/pqcVSQsgFrl/6IE=";
  };
  propagatedBuildInputs = [ bluetti-bt-lib ];
  # buildHomeAssistantComponent runs manifestCheckPhase regardless of doCheck;
  # skip it (requirements are satisfied via bluetti-bt-lib / HA core).
  dontCheckManifest = true;
}
