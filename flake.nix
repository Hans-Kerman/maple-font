{
  description = "Maple Mono built from this fork's frozen configuration";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs = { self, nixpkgs }:
    let
      systems = [ "x86_64-linux" ];
      forEachSystem = nixpkgs.lib.genAttrs systems;

      perSystem = system:
        let
          pkgs = nixpkgs.legacyPackages.${system};

          # Build dependencies pinned by uv.lock in pyproject.toml: keep them in
          # sync with the `dependencies` table, not with the dev group.
          python = pkgs.python312.withPackages (ps: with ps; [
            brotli
            fontmake
            fonttools
            glyphslib
            py7zr
            skia-pathops
            ttfautohint-py
          ]);

          # Upstream replaced the `cjk-base` release asset on 2026-11-22, so the
          # snapshot that this branch's fonts were built from is no longer
          # downloadable. This pins the current asset instead; its extracted
          # contents digest is written below so the build accepts the directory.
          # Result: Nix builds use the newer CJK base (WenYuan 1.110), while a
          # local `fonts/` rebuild keeps using the frozen `sources/cjk/cn/static`.
          cjkStaticBase = pkgs.fetchzip {
            url = "https://github.com/subframe7536/maple-font/releases/download/cjk-base/cn-base-static.zip";
            stripRoot = false;
            hash = "sha256-EcAStzuMcb/DtjG5RpwGGG3ySLec6dlFwUjlUaxjN1s=";
          };
          cjkStaticBaseDigest = "877313ee65f693b5ea6f848938a6567f9c64ef17ee4483b370ebb5a636978fcb";

          mapleMono = pkgs.stdenv.mkDerivation {
            pname = "maple-mono-custom";
            version = "8.0b3";

            src = ./.;

            nativeBuildInputs = [ python ];

            # Static hinted styles only: TTF-AutoHint is the hinted base used by
            # NF/NF-CN, so the unhinted TTF, OTF, WOFF2 and variable outputs are
            # skipped to keep the closure small.
            env = {
              SOURCE_DATE_EPOCH = "315532800";
              HOME = "/homeless-shelter";
            };

            postPatch = ''
              rm -rf sources/cjk/cn/static
              cp -r ${cjkStaticBase} sources/cjk/cn/static
              chmod -R u+w sources/cjk/cn/static
              printf '%s\n' ${cjkStaticBaseDigest} > sources/cjk/cn/static-cn.sha256
            '';

            buildPhase = ''
              runHook preBuild
              python build.py --format ttf
              runHook postBuild
            '';

            installPhase = ''
              runHook preInstall
              mkdir -p $out/share/fonts/{maple-mono,maple-mono-nerd-font,maple-mono-nerd-font-cn}
              cp fonts/TTF-AutoHint/*.ttf $out/share/fonts/maple-mono/
              cp fonts/NF/*.ttf $out/share/fonts/maple-mono-nerd-font/
              cp fonts/NF-CN/*.ttf $out/share/fonts/maple-mono-nerd-font-cn/
              runHook postInstall
            '';

            meta = with pkgs.lib; {
              description = "Maple Mono built with this repository's frozen config";
              homepage = "https://github.com/subframe7536/maple-font";
              license = licenses.ofl;
              platforms = platforms.unix;
            };
          };
        in
        {
          packages = {
            default = mapleMono;
            maple-mono-custom = mapleMono;
          };

          devShells.default = pkgs.mkShell {
            packages = with pkgs; [
              python312
              uv
              git
              fontforge
            ];
            env.UV_PYTHON_DOWNLOADS = "never";
          };
        };
    in
    {
      packages = forEachSystem (system: (perSystem system).packages);
      devShells = forEachSystem (system: (perSystem system).devShells);
    };
}