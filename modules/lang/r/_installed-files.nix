# A watch path for the files that R CMD INSTALL installs, but help pages,
# and R/, src/ and NAMESPACE, which reach processes through r-document-namespace's cascade.
{
  path = ".";
  include = [
    "DESCRIPTION"
    "LICENSE"
    "LICENCE"
    "NEWS"
    "NEWS.md"
  ]
  ++ map (dir: "${dir}/**") [
    "data"
    "demo"
    "exec"
    "inst"
  ];
  # File names in `include` match at any depth.
  exclude = [
    "tests/**"
    "vignettes/**"
  ];
}
