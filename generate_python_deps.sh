#!/bin/bash
# This is a bash script that generate dependencies for Spyder
# The generated files are spyder_deps_additional.json spyder_deps.json spyder_deps_numerical.json spyder_deps_rust.json spyder_deps_terminal.json
# Mark the script file as executable and run with ./generate_python_deps.sh

#First, update submodule in flatpak manifest
flatpak run org.flathub.flatpak-external-data-checker --edit-only org.spyder_ide.spyder.yaml &&

# KDE SDK 6.11 ships setuptools 80.10.2, setuptools-rust 1.14 requires 83
python3 flatpak-pip-generator setuptools_rust==1.13.0 hatchling exceptiongroup pyproject_metadata tomli setuptools_scm_git_archive setuptools_scm meson-python scikit_build_core expandvars hatch-fancy-pypi-readme puccinialin hatch-vcs mypy python-lsp-ruff nest-asyncio -o spyder_deps_additional && # This create some dependencies that is missing. exceptiongroup needed by ipython 8.15.0

# Resolve the same Spyder release as the manifest. The BaseApp supplies PyQt6 and WebEngine.
SPYDER_VERSION=$(sed -n '/^  - name: Spyder$/,/^  - name: /s/^ *tag: v//p' org.spyder_ide.spyder.yaml) &&
test -n "$SPYDER_VERSION" &&
pipgrip "spyder==${SPYDER_VERSION}" > spyder_pipgrip.txt &&

# Extract ruff version resolved by pipgrip to use precompiled wheels via req2flatpak
RUFF_VERSION=$(grep '^ruff==' spyder_pipgrip.txt | sed 's/ruff==//' | head -1) &&
# Match the ast-serialize source resolved for mypy to avoid compiling Rust offline
AST_SERIALIZE_VERSION=$(sed -nE 's|.*/ast_serialize-([0-9.]+)\.tar\.gz".*|\1|p' spyder_deps_additional.json | head -1) &&
test -n "$RUFF_VERSION" && test -n "$AST_SERIALIZE_VERSION" &&
req2flatpak --requirements "maturin==1.10.1" "ruff==${RUFF_VERSION}" "ast-serialize==${AST_SERIALIZE_VERSION}" --target-platforms 313-x86_64 313-aarch64 --outfile ruff.json &&

cp spyder_pipgrip.txt spyder_deps_list.txt && # Create a copy and we will work with the copy, pipgrip take a long time
sed -i -E '/^(spyder|pyqt|markupsafe)/d' spyder_deps_list.txt && # Remove deps that is already installed
#sed -i -E '/qtawesome/ s/.*/qtawesome==1.4.0/' spyder_deps_list.txt &&
sed -i '/packaging/d' spyder_deps_list.txt &&
sed -i '/^ruff==/d' spyder_deps_list.txt && # ruff is handled separately via ruff.json with precompiled wheels
# Move python lib that requires rust to spyder_deps_rust.txt. Rust dependencies is complicated
grep -E '^(jellyfish|jsonschema|rpds|cryptography|referencing|keyring|secretstorage|nbconvert|nbclient|nbformat|python-lsp-black|black|asyncssh|pygithub|bcrypt)' spyder_deps_list.txt > spyder_deps_rust.txt &&
sed -i -E '/^(jellyfish|jsonschema|rpds|cryptography|referencing|keyring|secretstorage|nbconvert|nbclient|nbformat|python-lsp-black|black|asyncssh|pygithub|bcrypt)/d' spyder_deps_list.txt &&
# The spyder_deps_list.txt will generate too large of a json file so split them to spyder_deps_1.txt, spyder_deps_2.txt, spyder_deps_3.txt
sed -n '1,50p' spyder_deps_list.txt > spyder_deps_1.txt && # Save the first 50 lines to spyder_deps_1.txt
sed -n '51,100p' spyder_deps_list.txt > spyder_deps_2.txt &&
sed -n '101,$p' spyder_deps_list.txt > spyder_deps_3.txt &&
# Use wheels for turbohtml because its source build needs python-sbom and newer Meson
sed -n '/^turbohtml==/p' spyder_deps_list.txt >> spyder_deps_rust.txt &&
sed -i '/^turbohtml==/d' spyder_deps_{1,2,3}.txt &&
# Generate .json file from spyder_deps_list.txt while ignoring some deps that is already include in the sdk
python3 flatpak-pip-generator --requirements-file spyder_deps_1.txt --ignore-installed mako,markdown,MarkupSafe,markupsafe,packaging,setuptools,scipy -o spyder_deps_1 &&
python3 flatpak-pip-generator --requirements-file spyder_deps_2.txt --ignore-installed mako,markdown,MarkupSafe,markupsafe,packaging,setuptools,scipy -o spyder_deps_2 &&
python3 flatpak-pip-generator --requirements-file spyder_deps_3.txt --ignore-installed mako,markdown,MarkupSafe,markupsafe,packaging,setuptools,scipy,nest-asyncio,nest_asyncio -o spyder_deps_3 &&

# Generate deps with req2flatpak for precompile lib because build from source need rust deps, install req2flatpak with 'pip3 install req2flatpak'
req2flatpak --requirements-file spyder_deps_rust.txt --target-platforms 313-x86_64 313-aarch64 --outfile spyder_deps_rust.json &&
# Generate recommended deps for some numerical libs for spyder, Matplotlib have issue building with newer pyparsing
python3 flatpak-pip-generator pybind11 pyparsing pillow cppy kiwisolver fonttools cycler contourpy openpyxl versioneer pandas pythran sympy patsy --ignore-installed MarkupSafe,scipy -o spyder_deps_numerical &&
# Statsmodels needs formulaic after SciPy. Reuse the numerical packages already built.
pipgrip formulaic > spyder_formulaic.txt &&
grep -E '^(formulaic|interface-meta|narwhals|wrapt)==' spyder_formulaic.txt > spyder_deps_formulaic.txt &&
req2flatpak --requirements-file spyder_deps_formulaic.txt --target-platforms 313-x86_64 313-aarch64 --outfile spyder_deps_formulaic.json &&
python3 flatpak-pip-generator terminado tornado coloredlogs -o spyder_deps_terminal && # Generate deps for spyder terminal plugins

rm -f spyder_pipgrip.txt spyder_formulaic.txt spyder_deps_{list,rust,formulaic,1,2,3}.txt # Remove text files
