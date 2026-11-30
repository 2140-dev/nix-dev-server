{ pkgs }:

let
  isLinux = pkgs.stdenv.hostPlatform.isLinux;
  binDirs = [
    "./build/bin"
    "./build/bin/qt"
  ];

  commonNativeBuildInputs = with pkgs; [
    byacc
    ccache
    llvmPackages_19.clang-tools
    llvmPackages_19.clang
    cmake
    gdb
    hexdump
    mold
    ninja
    pkg-config
    python312
    python312Packages.autopep8
    python312Packages.flake8
    python312Packages.mypy
    python312Packages.pyzmq
    python312Packages.requests
  ];

  # Linux-only deps go inside the conditional so darwin evaluation
  # never forces `linuxPackages.bcc` (which only exists on Linux).
  nativeBuildInputs =
    commonNativeBuildInputs
    ++ pkgs.lib.optionals isLinux (
      with pkgs;
      [
        libsystemtap
        linuxPackages.bcc
        linuxPackages.bpftrace
      ]
    );

  buildInputs = with pkgs; [
    boost
    libevent
    sqlite
    capnproto
    db4
    qrencode
    zeromq
    qt6.qtbase
    qt6.qttools
  ];

  shellHook = ''
    export CC=clang
    export CXX=clang++
    export CMAKE_GENERATOR="Ninja"
    export LDFLAGS="-fuse-ld=mold"
    export PATH=$PATH:${builtins.concatStringsSep ":" binDirs}

    ${pkgs.lib.optionalString isLinux ''
      # bcc's Python bindings ship as an egg outside the standard
      # site-packages tree; PYTHONPATH needs the egg path to import them.
      BCC_EGG=${pkgs.linuxPackages.bcc}/${pkgs.python3.sitePackages}/bcc-${pkgs.linuxPackages.bcc.version}-py3.${pkgs.python3.sourceVersion.minor}.egg
      if [ -f "$BCC_EGG" ]; then
        export PYTHONPATH="$PYTHONPATH:$BCC_EGG"
      else
        echo "Warning: bcc egg $BCC_EGG not found; bcc Python bindings unavailable."
      fi
    ''}
  '';
in
pkgs.mkShell {
  inherit nativeBuildInputs buildInputs shellHook;
}
