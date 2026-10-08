#!/usr/bin/env python3
"""Publish signed native content + installers. Existing ABI boundaries must match.
Usage: python tools/publish_updates.py --build b18 --notes 'Release notes' [--message-text ... ]
       python tools/publish_updates.py --set-message --channel-abi 2 --message-text '...' [--message-urls android=https://...]
Channels: ABI 2 clients read stable.json (forever); ABI >= 3 clients read stable-abi<N>.json. Publishing ABI N re-signs
every older channel with installer_abi=N, the new installers and a "fresh install" message (old clients ignore the
fields; the ABI-2 farewell patcher and ABI >= 3 bootstraps show them on a launch banner). See docs/CHECKPOINT-b40-abi3.md.
Run tools/install_update_nginx.sh once to expose the data-pool directory.
Signing key stays outside the repository/web root. stable.json is replaced last.
"""
import argparse,base64,hashlib,html,json,os,re,shutil,subprocess,tempfile,zipfile
from pathlib import Path
from build_content_patch import build as build_patch
ROOT=Path(__file__).resolve().parents[1]
BASE='https://bmeares.com/greenville/update/'

def digest(path):
    with path.open('rb') as stream: return hashlib.file_digest(stream,'sha256').hexdigest()

def sign(payload,key):
    raw=json.dumps(payload,separators=(',',':'),sort_keys=True)
    signature=subprocess.run(['openssl','dgst','-sha256','-sign',str(key)],input=raw.encode(),capture_output=True,check=True).stdout
    return json.dumps({'payload':raw,'signature':base64.b64encode(signature).decode()},separators=(',',':'))+'\n'

def channel_name(abi):
    return 'stable.json' if abi<=2 else f'stable-abi{abi}.json'

def read_payload(path):
    return json.loads(json.loads(path.read_text())['payload'])

def message_from(args,default=None):
    """The optional signed launch-banner message (see updater.gd message_spec)."""
    if getattr(args,'clear_message',False):return None
    if not args.message_text:return default
    m={'id':args.message_id or hashlib.sha256(args.message_text.encode()).hexdigest()[:16],'text':args.message_text,'severity':args.message_severity}
    assert len(args.message_text)<=400 and m['severity'] in ('info','warning','critical')
    if args.message_url:m['url']=args.message_url
    if args.message_urls:m['urls']=dict(kv.split('=',1) for kv in args.message_urls.split(','))
    for u in [m.get('url','')]+list(m.get('urls',{}).values()):assert not u or u.startswith('https://'),u
    if args.message_link_label:m['link_label']=args.message_link_label
    if args.message_abis:m['abis']=[int(a) for a in args.message_abis.split(',')]
    if args.message_platforms:m['platforms']=args.message_platforms.split(',')
    if args.message_min_version:m['min_version']=args.message_min_version
    if args.message_max_version:m['max_version']=args.message_max_version
    return m

def resign_channel(root,abi,key,update):
    """Re-sign an existing channel's payload with changed banner fields (version and platforms untouched), atomically."""
    path=root/channel_name(abi)
    if not path.exists():return False
    payload=read_payload(path)
    assert payload.get('abi')==abi, f'{path.name} carries abi {payload.get("abi")}, expected {abi}'
    for k,v in update.items():
        if v is None:payload.pop(k,None)
        else:payload[k]=v
    envelope=sign(payload,key)
    verify(envelope)
    (root/(path.name+'.next')).write_text(envelope)
    (root/(path.name+'.next')).replace(path)
    print(f'RESIGNED {path.name} ({payload["version"]}, abi {abi}): '+', '.join(sorted(update)),flush=True)
    return True

def verify(envelope):
    raw=json.loads(envelope)
    with tempfile.NamedTemporaryFile() as sig:
        sig.write(base64.b64decode(raw['signature']));sig.flush()
        subprocess.run(['openssl','dgst','-sha256','-verify',str(ROOT/'game/update/public.pem'),'-signature',sig.name],input=raw['payload'].encode(),check=True,capture_output=True)

def script_classes(pack):
    """(class, base, path) of every global script class a content pack registers. Launchers read the class
    registry from their own install at startup (before GameUpdate mounts content), so a content release may
    not add, remove or move a class_name under the same ABI: an old launcher would not resolve it."""
    raw=''
    if str(pack).endswith('.zip'):
        with zipfile.ZipFile(pack) as z:
            raw=z.read('.godot/global_script_class_cache.cfg').decode()
    return sorted(re.findall(r'"base": &"(\w+)",\s*"class": &"(\w+)",.*?"path": "([^"]+)"',raw,re.S))

def main():
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--build')
    ap.add_argument('--notes')
    ap.add_argument('--root',type=Path,default=Path('/mnt/data_pool/greenville/update'))
    ap.add_argument('--key',type=Path,default=Path.home()/'.config/swamp-rabbit-surfers/update-signing.pem')
    # launch banner (signed message); with --set-message these re-sign --channel-abi's channel only
    ap.add_argument('--set-message',action='store_true',help='re-sign one channel with a new message; no release')
    ap.add_argument('--channel-abi',type=int)
    ap.add_argument('--clear-message',action='store_true')
    ap.add_argument('--message-text');ap.add_argument('--message-id');ap.add_argument('--message-severity',default='info')
    ap.add_argument('--message-url');ap.add_argument('--message-urls',help='platform=https://...,platform=...')
    ap.add_argument('--message-link-label');ap.add_argument('--message-abis');ap.add_argument('--message-platforms')
    ap.add_argument('--message-min-version');ap.add_argument('--message-max-version')
    ap.add_argument('--legacy-message-text',help='override the default fresh-install text written to older channels')
    args=ap.parse_args()
    if args.set_message:
        assert args.channel_abi and (args.message_text or args.clear_message), '--set-message needs --channel-abi and --message-text (or --clear-message)'
        assert resign_channel(args.root,args.channel_abi,args.key,{'message':message_from(args)}), f'no {channel_name(args.channel_abi)} under {args.root}'
        return
    assert args.build and args.notes, '--build and --notes are required'
    assert len(args.notes)<=240, "Keep release notes within 240 characters for the in-game update screen."
    assert re.fullmatch(r'b[0-9]+',args.build)
    release=ROOT/f'build/{args.build}-release'
    subprocess.run(['sha256sum','-c','SHA256SUMS'],cwd=release,check=True)
    provenance=json.loads((release/'release-source.json').read_text())
    launcher=json.loads((release/'launcher-source.json').read_text()) if (release/'launcher-source.json').exists() else {}
    provenance.update(launcher)
    for name,expected in provenance.items():assert digest(ROOT/name)==expected, f'Source changed after export: {name}'
    version=re.search(r'config/version="([^"]+)"',(ROOT/'game/project.godot').read_text()).group(1)
    abi=int(re.search(r'const ABI := (\d+)',(ROOT/'game/update/updater.gd').read_text()).group(1))
    with tempfile.TemporaryDirectory(prefix='srs-engine-info-') as directory:
        probe=Path(directory)/'version.gd'
        probe.write_text('extends SceneTree\nfunc _initialize():\n print("ENGINE ",Engine.get_version_info().string)\n quit()\n')
        result=subprocess.run(['godot','--headless','--script',str(probe)],capture_output=True,text=True,check=True)
        engine=next(line[7:] for line in result.stdout.splitlines() if line.startswith('ENGINE '))
    # Updates cannot change the running engine, initial ProjectSettings, first
    # autoload or native extension ABI. Refuse publication instead of claiming
    # these unsupported changes will activate from a resource pack.
    project=re.sub(r'config/version="[^"]+"','config/version="CONTENT_VERSION"',(ROOT/'game/project.godot').read_text())
    boundary={'engine':engine,'project':hashlib.sha256(project.encode()).hexdigest(),
              'launcher':launcher,'bootstrap':digest(ROOT/'game/update/updater.gd'),'public_key':digest(ROOT/'game/update/public.pem'),
              'native_export_options':[line for line in (ROOT/'game/export_presets.cfg').read_text().splitlines() if line.startswith(('permissions/','architectures/','binary_format/','package/unique_name='))],
              'native':{str(p.relative_to(ROOT/'game')):digest(p) for p in sorted((ROOT/'game/addons').rglob('*')) if p.is_file() and (p.suffix in ('.so','.dylib','.gdextension') or '.framework/' in str(p))}}
    args.root.mkdir(parents=True,exist_ok=True)
    boundary_path=args.root/f'abi-{abi}.json'
    if boundary_path.exists():
        assert json.loads(boundary_path.read_text())==boundary, 'Native/bootstrap boundary changed: bump ABI and ship a new installer.'
    stable=args.root/channel_name(abi)
    if stable.exists():
        previous=json.loads(json.loads(stable.read_text())['payload'])['version']
        assert tuple(map(int,version.split('.')))>tuple(map(int,previous.split('.'))), 'Stable releases must increase monotonically.'
    destination=args.root/'releases'/version
    assert not destination.exists(), 'Release versions are immutable; increment the version.'
    stage=args.root/f'.staging-{version}-{os.getpid()}'
    stage.mkdir()
    try:
        platforms={}
        files={'linux':release/f'swamp_rabbit_surfers-{version}-linux.tar.gz',
               'android':release/f'android/swamp_rabbit_surfers-{version}.apk',
               'macos':release/f'macos/swamp_rabbit_surfers-{version}-macos.zip'}
        for platform,installer in files.items():
            assert installer.exists(), installer
            shutil.copy2(installer,stage/installer.name)
            pack=stage/f'{platform}-content.pck'
            if (release/'content').exists():
                pack=stage/(platform+'-content'+('.zip' if platform=='android' else '.pck'))
                shutil.copy2(release/'content'/pack.name,pack)
            elif platform=='linux': shutil.copy2(release/'linux/swamp_rabbit_surfers.pck',pack)
            elif platform=='macos':
                with zipfile.ZipFile(installer) as source:
                    names=[name for name in source.namelist() if name.endswith('.pck')]
                    assert len(names)==1, names
                    with source.open(names[0]) as src, pack.open('wb') as dst: shutil.copyfileobj(src,dst)
            else:
                pack=stage/'android-content.zip'
                with zipfile.ZipFile(installer) as source, zipfile.ZipFile(pack,'w',compression=zipfile.ZIP_DEFLATED,compresslevel=6) as target:
                    for entry in source.infolist():
                        if entry.filename.startswith('assets/') and not entry.is_dir():
                            target.writestr(entry.filename.removeprefix('assets/'),source.read(entry))
            platforms[platform]={'url':BASE+f'releases/{version}/{pack.name}','bytes':pack.stat().st_size,'sha256':digest(pack),
                                 'installer':BASE+f'releases/{version}/{installer.name}'}
        # b39: Windows ships as a plain full download (exe + pck zip) in the release folder and on the
        # index page only. It is not in stable.json's platforms: updater.gd has no windows platform_id and
        # adding one would move the bootstrap/ABI boundary for every existing client.
        downloads=[]
        windows=release/f'swamp_rabbit_surfers-{version}-windows.zip'
        if windows.exists():
            shutil.copy2(windows,stage/windows.name)
            downloads.append(('Windows (64-bit) full download',BASE+f'releases/{version}/{windows.name}'))
        # Publish patches against EVERY compatible release, not just the newest two,
        # so a player who skipped one or more updates still gets a small patch from
        # the pack they actually have installed. Releases are full snapshots, so one
        # patch from any base reconstructs the complete new pack (nothing is missed);
        # a base without a usable patch falls back to the verified full download.
        candidates=[]
        for old in (args.root/'releases').glob('*/manifest.json'):
            prior=json.loads(json.loads(old.read_text())['payload'])
            if prior.get('abi')==abi and prior.get('engine')==engine:
                candidates.append((tuple(map(int,prior['version'].split('.'))),old.parent,prior))
        for _order,old_dir,prior in sorted(candidates,reverse=True):
            for platform,item in platforms.items():
                old_item=prior.get('platforms',{}).get(platform,{})
                if not old_item:continue
                base_pack=old_dir/old_item['url'].rsplit('/',1)[-1]
                new_pack=stage/item['url'].rsplit('/',1)[-1]
                patch_file=stage/f"{platform}-from-{prior['version']}.patch.zip"
                try:
                    info=build_patch(base_pack,new_pack,patch_file)
                except ValueError:
                    patch_file.unlink(missing_ok=True)
                    continue
                if info['bytes']>=item['bytes']*.85:
                    patch_file.unlink()
                    continue
                info.update(url=BASE+f'releases/{version}/{patch_file.name}',from_version=prior['version'])
                item.setdefault('patches',[]).append(info)
                print(f"PATCH {platform} {prior['version']} -> {version}: {info['bytes']} bytes / {item['bytes']} full",flush=True)
        for platform,item in platforms.items():
            patched={p['from_version'] for p in item.get('patches',[])}
            missing=[c[2]['version'] for c in sorted(candidates) if c[2]['version'] not in patched and c[2].get('platforms',{}).get(platform)]
            print(f"COVERAGE {platform}: patches from {len(patched)} of {len(patched)+len(missing)} compatible releases"+(f"; full download from {', '.join(missing)}" if missing else ''),flush=True)
        # b40: the global class registry is part of the launcher boundary (see script_classes); recorded beside
        # abi-N.json rather than inside it, so the existing boundary file still compares equal.
        classes=script_classes(stage/'android-content.zip')
        assert classes, 'android-content.zip has no global class cache'
        classes_path=args.root/f'abi-{abi}-classes.json'
        if not classes_path.exists():
            known=[c[1] for c in sorted(candidates) if (c[1]/'android-content.zip').exists()]
            recorded=script_classes(known[-1]/'android-content.zip') if known else classes
        else: recorded=[tuple(c) for c in json.loads(classes_path.read_text())]
        if abi>=3 and classes!=recorded:
            # ABI 3: Godot 4.7 refreshes the global class list when GameUpdate mounts a pack (check_updater's class
            # fixture proves an added / moved / rebased class_name resolves), so this is informational from ABI 3 on.
            print(f'CLASSES changed under ABI {abi} (allowed from ABI 3): {sorted(set(classes)^set(recorded))}',flush=True)
        else: assert classes==recorded, f'class_name set changed under ABI {abi} (launchers in the field keep their own registry): {sorted(set(classes)^set(recorded))}. Remove the class_name (preload the script instead) or bump the ABI and ship new installers.'
        installers={platform:item['installer'] for platform,item in platforms.items()}
        if windows.exists():installers['windows']=BASE+f'releases/{version}/{windows.name}'
        payload={'schema':1,'version':version,'abi':abi,'engine':engine,'notes':args.notes,'platforms':platforms,
                 'installer_abi':abi,'installers':installers}
        message=message_from(args)
        if message:payload['message']=message
        envelope=sign(payload,args.key)
        # Assert the private signing key actually matches the bundled trust root.
        raw=json.loads(envelope)
        sig=stage/'signature.tmp';sig.write_bytes(base64.b64decode(raw['signature']))
        subprocess.run(['openssl','dgst','-sha256','-verify',str(ROOT/'game/update/public.pem'),'-signature',str(sig)],input=raw['payload'].encode(),check=True)
        sig.unlink()
        (stage/'manifest.json').write_text(envelope)
        (stage/'SHA256SUMS').write_text(''.join(f'{digest(p)}  {p.name}\n' for p in sorted(stage.iterdir()) if p.is_file()))
        for p in stage.iterdir():p.chmod(0o644)
        stage.chmod(0o755)
        destination.parent.mkdir(exist_ok=True)
        stage.rename(destination)
        boundary_path.write_text(json.dumps(boundary,indent=2)+'\n')
        classes_path.write_text(json.dumps(classes,indent=1)+'\n')
        index='<!doctype html><meta name="viewport" content="width=device-width"><title>Greenville updates</title><style>body{max-width:48rem;margin:3rem auto;padding:1rem;background:#14251f;color:#fff3d8;font:20px system-ui}a{color:#ffd38b}li{margin:1rem 0}</style>'
        index+=f'<h1>Swamp Rabbit Surfers {html.escape(version)}</h1><p>{html.escape(args.notes)}</p><p>Install this small launcher once (players of 2.19 and earlier: install it over your existing app; slots are kept), then download game data on first launch. Installed data works offline. Future compatible updates are available in Settings → Game updates, or from the pause menu. Slots and saves are preserved.</p><ul>'
        for platform,item in platforms.items():index+=f'<li><a href="{html.escape(item["installer"])}">{platform.title()} installer</a></li>'
        for label,url in downloads:index+=f'<li><a href="{html.escape(url)}">{html.escape(label)}</a></li>'
        index+='</ul><p>Linux / Steam Deck: extract the complete archive and run launch.sh. Android: install over your existing app. macOS: the app is ad-hoc signed, not notarized.'+(' Windows: extract the whole folder and run swamp_rabbit_surfers.exe; it is unsigned and does not update in-game, so download new versions here.' if downloads else '')+'</p><p>Compatible updates use verified small patches when installed data supports them; a full download remains the fallback. Content updates apply after closing and reopening. Engine or native-library upgrades require a new installer.</p>'
        (args.root/'index.html.next').write_text(index)
        (args.root/'index.html.next').replace(args.root/'index.html')
        (args.root/(stable.name+'.next')).write_text(envelope)
        (args.root/(stable.name+'.next')).replace(stable)
        print(f'Published {version} on {stable.name}: {BASE}',flush=True)
        # Tell every older ABI's clients to reinstall: their channel keeps its release, gains the banner fields.
        legacy={'id':f'fresh-install-abi{abi}','severity':'critical','link_label':'Download',
                'text':args.legacy_message_text or 'A new version of Swamp Rabbit Surfers needs a fresh install. Download it and install it over this one (your slots are kept), then open it.',
                'url':BASE,'urls':installers}
        for old_abi in range(2,abi):
            resign_channel(args.root,old_abi,args.key,{'installer_abi':abi,'installers':installers,'message':legacy})
    finally:
        if stage.exists():shutil.rmtree(stage)
if __name__=='__main__':main()
