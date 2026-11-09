"""Read-only hashes of real player data, Steam artwork/controller setup and launchers."""
import hashlib
from pathlib import Path


def snapshot():
    home = Path.home()
    data = home / '.local/share/godot/app_userdata/Swamp Rabbit Surfers'
    result = {'userdata': {}, 'steam': {}, 'launchers': {}}
    for path in sorted(data.rglob('*')):
        relative = path.relative_to(data)
        if not path.is_file() or any(part in {'cache', 'shader_cache', 'vulkan', 'logs'} for part in relative.parts):
            continue
        if relative.parts[0].startswith('updates') and path.suffix in {'.pck', '.zip', '.part'}:
            continue
        with path.open('rb') as handle:
            result['userdata'][str(relative)] = hashlib.file_digest(handle, 'sha256').hexdigest()
    steam_roots = {path.resolve() for path in [home / '.local/share/Steam', home / '.steam/steam',
                   home / '.steam/root'] if path.exists()}
    for steam in steam_roots:
        for pattern in ['userdata/*/config/shortcuts.vdf', 'userdata/*/config/grid/**/*',
                        'userdata/*/config/controller_configs/**/*',
                        'steamapps/common/Steam Controller Configs/*/config/3952275896/**/*']:
            for path in steam.glob(pattern):
                if path.is_file():
                    with path.open('rb') as handle:
                        result['steam'][str(path)] = hashlib.file_digest(handle, 'sha256').hexdigest()
    for path in (home / 'Games/SwampRabbitSurfers').glob('launch*.sh'):
        result['launchers'][path.name] = hashlib.sha256(path.read_bytes()).hexdigest()
    return result
