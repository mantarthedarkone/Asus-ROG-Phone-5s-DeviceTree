#!/usr/bin/env python3
"""Package stock vendor executables that the image's init rcs start but no
module installs (the "works on a GSI, not on ours" gap).

Run from the lineage root after a build (it reads OUT to see what the image
already has):
    python3 device/asus/anakin/tools/gen_stock_extras.py

Writes:
  vendor/asus/anakin/proprietary/vendor/{bin,lib,lib64}/Android.bp
  device/asus/anakin/stock-extras.mk   (PRODUCT_PACKAGES + rc copies)
and prints anything it could not resolve.
"""
import glob, os, re, subprocess, sys

P = 'vendor/asus/anakin/proprietary/vendor'
O = 'out/target/product/anakin/vendor'
SYS = 'out/target/product/anakin/system'

# Deliberately excluded: crash-loopers gated elsewhere, debug/factory tools.
DENY = {
    'ipacm',  # source build segfaults; stock blob clashes with source module
    'android.hardware.biometrics.fingerprint@2.1-service',
    'android.hardware.biometrics.face@1.0-service.faceauth',
    'vendor.ims.glovemode@1.0-service', 'vendor.ims.wifiantennamode@1.0-service',
    'vendor.asus.wifi.netutil@1.0-service', 'vendor.asus.wifi.netutil@1.1-service',
    'netutild_V1.1', 'vendor.asus.hardware2.vibratorcontrol2.service',
    'vendor.ozoaudio.media.c2@1.0-service',
    'savelogmtp.sh', 'saveramdump.sh', 'init.asus.ramdump.sh', 'init.asus.piq.sh',
    'init.asus.kernelmessage.sh', 'init.asus.writeversion.sh', 'top2Dropbox',
    'mmid', 'qttestservice', 'irisdbgd', 'install-recovery.sh',
    # Wi-Fi Display stack: needs platform-only drm HIDL / ubsan libs.
    'wfdhdcphalservice', 'wfdvndservice', 'wifidisplayhalservice',
}
# Stock rc files to ship that no module installs (service binary present).
EXTRA_RCS = [
    'android.hardware.camera.provider@2.4-service_64.rc',
    'android.hardware.atrace@1.0-service.rc',
    'android.hardware.cas@1.2-service.rc',
    'android.hardware.media.omx@1.0-service.rc',
    'android.hardware.memtrack@1.0-service.rc',
    'android.hardware.nfc@1.2-service.rc',
]
# Always-present for vendor processes (LLNDK / bionic).
LLNDK = {'libc.so', 'libm.so', 'libdl.so', 'liblog.so', 'libvndksupport.so',
         'libnativewindow.so', 'libsync.so', 'libandroid_net.so', 'libEGL.so',
         'libGLESv1_CM.so', 'libGLESv2.so', 'libGLESv3.so', 'libvulkan.so',
         'libmediandk.so', 'libbinder_ndk.so', 'libcgrouprc.so', 'libselinux.so',
         'libft2.so', 'libRS.so', 'libdl_android.so', 'libneuralnetworks.so'}


def elf_info(path):
    with open(path, 'rb') as f:
        head = f.read(5)
    if head[:4] != b'\x7fELF':
        return None
    return 64 if head[4] == 2 else 32


def needed(path):
    out = subprocess.run(['readelf', '-d', path], capture_output=True, text=True).stdout
    return re.findall(r'NEEDED\)\s+Shared library: \[([^\]]+)\]', out)


def rc_executables():
    exes = set()
    pat = re.compile(r'(?:^service\s+\S+\s+|^\s*exec\S*\s+(?:\S+\s+)*?--\s+|^\s*exec_background\s+(?:\S+\s+)*?--\s+)'
                     r'(/(?:system/)?vendor/bin/\S+)', re.M)
    for f in glob.glob(O + '/etc/init/**/*.rc', recursive=True):
        for e in pat.findall(open(f, errors='ignore').read()):
            exes.add(e.replace('/system/vendor', '/vendor')[len('/vendor/'):])
    for rc in EXTRA_RCS:
        t = open(f'{P}/etc/init/{rc}', errors='ignore').read()
        for e in pat.findall(t):
            exes.add(e.replace('/system/vendor', '/vendor')[len('/vendor/'):])
    return exes


def own_outputs():
    """Files our previously generated modules install; not 'already present'."""
    own = set()
    for ld in ('bin', 'lib', 'lib64'):
        bp = f'{P}/{ld}/Android.bp'
        if os.path.exists(bp):
            for src in re.findall(r'srcs?: \[?"([^"]+)"', open(bp).read()):
                own.add(f'{ld}/{src}')
    return own


def source_providers():
    """Install path (vendor-relative) -> PRODUCT_PACKAGES name for non-blob
    Soong modules, so blobs never clash with a source module's install rule."""
    prov = {}
    mk = 'out/soong/installs-lineage_anakin.mk'
    if not os.path.exists(mk):
        return prov
    rx = re.compile(r'^out/target/product/anakin/vendor/(\S+): out/soong/\.intermediates/(\S+?)/([^/]+)/(android_[^/]+)/')
    for line in open(mk, errors='ignore'):
        m = rx.match(line)
        if not m or m[2].startswith('vendor/asus/anakin'):
            continue
        rel, d, mod, variant = m[1], m[2], m[3], m[4]
        core = glob.glob(f'out/soong/.intermediates/{d}/{mod}/android_arm64_*shared')
        vendor_variant = variant.startswith('android_vendor')
        prov[rel] = mod + ('.vendor' if vendor_variant and core else '')
    return prov


def in_image(rel, own):
    return os.path.exists(f'{O}/{rel}') and rel not in own


def main():
    own = own_outputs()
    prov = source_providers()
    from_source = set()
    bins, scripts, unresolved = [], [], []
    for rel in sorted(rc_executables()):
        base = os.path.basename(rel)
        if base in DENY or in_image(rel, own):
            continue
        src = f'{P}/{rel}'
        if not os.path.exists(src):
            unresolved.append(f'exe not in blobs: {rel}')
            continue
        bits = elf_info(src)
        (bins if bits else scripts).append((rel, bits))

    libs = {32: set(), 64: set()}
    seen = set()
    todo = [(f'{P}/{rel}', bits) for rel, bits in bins]
    while todo:
        path, bits = todo.pop()
        ld = 'lib64' if bits == 64 else 'lib'
        for l in needed(path):
            key = (l, bits)
            if key in seen or l in LLNDK:
                continue
            seen.add(key)
            if in_image(f'{ld}/{l}', own):
                continue
            if f'{ld}/{l}' in prov:
                from_source.add(prov[f'{ld}/{l}'])
                continue
            src = f'{P}/{ld}/{l}'
            if os.path.exists(src):
                libs[bits].add(l)
                todo.append((src, bits))
            elif os.path.exists(f'{SYS}/{ld}/{l}'):
                unresolved.append(f'{bits}-bit {l}: platform lib, needs <name>.vendor (for {os.path.basename(path)})')
            else:
                unresolved.append(f'{bits}-bit {l}: not in blobs or system (for {os.path.basename(path)})')

    header = ('// GENERATED by device/asus/anakin/tools/gen_stock_extras.py - do not edit.\n'
              '// Stock vendor files the init rcs need but no extracted module installed.\n\n')

    def mod(name):
        return 'anakin_' + name.replace('@', '_at_').replace('.so', '') if name.endswith('.so') else 'anakin_' + name

    # bin/Android.bp
    out, pk = [header], []
    for rel, bits in bins:
        b = os.path.basename(rel)
        sub = os.path.dirname(rel)[len('bin'):].lstrip('/')
        out.append(f'cc_prebuilt_binary {{\n    name: "{mod(b)}",\n    stem: "{b}",\n'
                   f'    srcs: ["{os.path.join(sub, b) if sub else b}"],\n'
                   + (f'    relative_install_path: "{sub}",\n' if sub else '')
                   + f'    vendor: true,\n    check_elf_files: false,\n    strip: {{ none: true }},\n'
                   f'    compile_multilib: "{bits}",\n}}\n\n')
        pk.append(mod(b))
    for rel, _ in scripts:
        b = os.path.basename(rel)
        sub = os.path.dirname(rel)[len('bin'):].lstrip('/')
        out.append(f'sh_binary {{\n    name: "{mod(b)}",\n    src: "{os.path.join(sub, b) if sub else b}",\n'
                   f'    filename: "{b}",\n' + (f'    sub_dir: "{sub}",\n' if sub else '')
                   + '    vendor: true,\n}\n\n')
        pk.append(mod(b))
    open(f'{P}/bin/Android.bp', 'w').write(''.join(out))

    for bits, ld in ((64, 'lib64'), (32, 'lib')):
        out = [header]
        for l in sorted(libs[bits]):
            n = mod(l) + ('' if bits == 64 else '_32')
            out.append(f'cc_prebuilt_library_shared {{\n    name: "{n}",\n    stem: "{l[:-3]}",\n'
                       f'    srcs: ["{l}"],\n    vendor: true,\n    check_elf_files: false,\n'
                       f'    strip: {{ none: true }},\n    compile_multilib: "{bits}",\n}}\n\n')
            pk.append(n)
        bp = f'{P}/{ld}/Android.bp'
        if libs[bits]:
            open(bp, 'w').write(''.join(out))
        elif os.path.exists(bp):
            os.remove(bp)

    mk = ['# GENERATED by device/asus/anakin/tools/gen_stock_extras.py - do not edit.',
          '# Inherited from device.mk. Stock vendor daemons/scripts started by the',
          '# image init rcs plus their library closure, and stock rcs no module ships.',
          '', 'PRODUCT_PACKAGES += \\']
    mk += [f'    {p} \\' for p in sorted(pk) + sorted(from_source)]
    mk += ['    libcurl.vendor \\', '    libsysutils.vendor', '', 'PRODUCT_COPY_FILES += \\']
    # Installed as *.anakin.rc: AOSP source modules of the same names leak an
    # install rule for the original rc path even when the stock prebuilt wins.
    mk += [f'    {P}/etc/init/{rc}:$(TARGET_COPY_OUT_VENDOR)/etc/init/{rc[:-3]}.anakin.rc \\' for rc in EXTRA_RCS]
    mk[-1] = mk[-1][:-2]
    open('device/asus/anakin/stock-extras.mk', 'w').write('\n'.join(mk) + '\n')

    print('from source modules:', ' '.join(sorted(from_source)) or '-')
    print(f'{len(bins)} binaries, {len(scripts)} scripts, '
          f'{len(libs[64])} lib64, {len(libs[32])} lib32')
    for u in sorted(set(unresolved)):
        print('UNRESOLVED', u)


if __name__ == '__main__':
    sys.exit(main())
