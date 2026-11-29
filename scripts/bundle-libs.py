#!/usr/bin/env python3
"""Copy third-party dylibs into the app and verify the bundled dependency graph."""
from pathlib import Path
import subprocess, shutil, sys, json, plistlib, os
app = Path(sys.argv[1]).resolve()
mpv_prefix = Path(os.environ.get('LUMA_MPV_PREFIX', '/opt/homebrew')).resolve()
frameworks = app / 'Contents/Frameworks'
frameworks.mkdir(parents=True, exist_ok=True)
with (app / 'Contents/Info.plist').open('rb') as info:
    main = app / 'Contents/MacOS' / plistlib.load(info)['CFBundleExecutable']
seen = {}
inventory = []
def run(*args): return subprocess.check_output(args, text=True)
def dependencies(file):
    # otool lists LC_ID_DYLIB before the actual dependencies of a dynamic library.
    first_dependency = 2 if file.suffix == '.dylib' else 1
    return [line.strip().split(' (')[0] for line in run('otool', '-L', str(file)).splitlines()[first_dependency:]]
def copy_library(path):
    source = Path(path)
    name = source.name
    if name in seen:
        if seen[name] != source.resolve(): raise RuntimeError(f'Conflicting library: {name}')
        return frameworks / name
    seen[name] = source.resolve()
    target = frameworks / name
    shutil.copy2(source, target)
    target.chmod(0o755)
    inventory.append({'file': name, 'source': str(source.resolve())})
    if source.resolve().is_relative_to(mpv_prefix / 'lib') and name.startswith('libmpv.'):
        license_source = mpv_prefix / 'share/licenses/mpv'
        if license_source.is_dir():
            shutil.copytree(license_source, app / 'Contents/Resources/ThirdParty/mpv', dirs_exist_ok=True)
    # Preserve license files. Installation receipts can contain local user paths.
    parts = source.resolve().parts
    if 'Cellar' in parts:
        index = parts.index('Cellar')
        root = Path(*parts[:index+3])
        license_dir = app / 'Contents/Resources/ThirdParty' / root.parent.name
        license_dir.mkdir(parents=True, exist_ok=True)
        for candidate in root.rglob('*'):
            if candidate.is_file() and candidate.name.lower().startswith(('copying', 'license', 'copyright')):
                relative = candidate.relative_to(root)
                destination = license_dir / relative
                destination.parent.mkdir(parents=True, exist_ok=True)
                shutil.copy2(candidate, destination)
    subprocess.run(['install_name_tool','-id','@rpath/'+name,str(target)],check=True)
    rewrite(target, source)
    return target

def rewrite(file, original=None):
    for dep in dependencies(file):
        source = Path(dep)
        if dep.startswith('@rpath/'):
            relative = Path(dep.removeprefix('@rpath/'))
            roots = [mpv_prefix / 'lib', Path('/opt/homebrew/lib')]
            if original is not None:
                roots.insert(0, original.resolve().parent)
            source = next((root / relative for root in roots if (root / relative).is_file()), None)
            if source is None:
                raise RuntimeError(f'Cannot resolve {dep} required by {file.name}')
        if source.is_relative_to('/opt/homebrew') or source.is_relative_to(mpv_prefix / 'lib'):
            library = copy_library(source)
            prefix = '@executable_path/../Frameworks/' if original is None else '@loader_path/'
            replacement = prefix + library.name
            subprocess.run(['install_name_tool','-change',dep,replacement,str(file)],check=True,stderr=subprocess.DEVNULL)

rewrite(main)
helpers = [app / "Contents/Helpers" / name for name in ("ffmpeg", "ffprobe", "rclone")]
for helper in helpers:
    rewrite(helper)

for file in [main, *helpers, *frameworks.glob('*.dylib')]:
    for dep in dependencies(file):
        if dep.startswith(('/System/Library/', '/usr/lib/')):
            continue
        if dep.startswith(('@loader_path/', '@executable_path/')):
            target = (file.parent / dep.split('/', 1)[1]).resolve()
            if target.is_relative_to(frameworks) and target.is_file():
                continue
        raise RuntimeError(f'Unbundled dependency {dep} required by {file.name}')
(app / 'Contents/Resources/ThirdParty-libraries.json').write_text(json.dumps(inventory,indent=2))
print(f'Bundled {len(seen)} dynamic libraries')
