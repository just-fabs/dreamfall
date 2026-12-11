#!/usr/bin/env python3
"""Prüft die Signatur einer Release-APK (Review R1-12 / Runde 2).

Aufruf: pruefe_signatur.py APK ERWARTETER_SHA256_FINGERPRINT [--apksigner PFAD]

Prüft: (1) Signatur gültig, (2) Zertifikat ist NICHT 'CN=Android Debug',
(3) SHA-256 des Signaturzertifikats entspricht dem erwarteten Fingerprint.
Mit --apksigner: Android-Build-Tool (CI) — das prüft die kryptografische
Gültigkeit der Signatur. Ohne: eigener Parser des APK Signing Blocks (v2/v3)
+ openssl für den DN. Dieser lokale Zweig liest nur Struktur und Zertifikat;
er prüft die Signatur NICHT kryptografisch (das kann nur apksigner) und sagt
das in seiner Meldung auch (Review R3-06). Exit 0 = ok, 1 = Fehler.
"""
import hashlib
import re
import struct
import subprocess
import sys


def fehler(msg):
    print(f'FEHLER: {msg}')
    sys.exit(1)


def norm(fp):
    return re.sub(r'[^0-9a-f]', '', fp.lower())


def zertifikat_aus_signing_block(path):
    """Gibt das erste Signer-Zertifikat (DER) aus dem v3- bzw. v2-Block zurück."""
    data = open(path, 'rb').read()
    eocd = data.rfind(b'PK\x05\x06')
    if eocd < 0:
        fehler('kein ZIP-Ende gefunden')
    cd_off = struct.unpack('<I', data[eocd + 16:eocd + 20])[0]
    if data[cd_off - 16:cd_off] != b'APK Sig Block 42':
        fehler('kein APK Signing Block (v2/v3) — APK nicht signiert?')
    blk_size = struct.unpack('<Q', data[cd_off - 24:cd_off - 16])[0]
    pos, end = cd_off - blk_size - 8 + 8, cd_off - 24
    pairs = {}
    while pos < end:
        ln = struct.unpack('<Q', data[pos:pos + 8])[0]
        pid = struct.unpack('<I', data[pos + 8:pos + 12])[0]
        pairs[pid] = data[pos + 12:pos + 8 + ln]
        pos += 8 + ln
    val = pairs.get(0xF05368C0) or pairs.get(0x7109871A)
    if val is None:
        fehler('weder v3- noch v2-Signatur im Signing Block')

    def u32(b, o):
        return struct.unpack('<I', b[o:o + 4])[0]

    # signers (len) -> signer (len) -> signed data (len) -> digests (len), certs (len)
    o = 4
    o += 4  # erster Signer: Länge
    sd_len = u32(val, o)
    sd = val[o + 4:o + 4 + sd_len]
    d_len = u32(sd, 0)
    c_off = 4 + d_len
    certs = sd[c_off + 4:c_off + 4 + u32(sd, c_off)]
    first = certs[4:4 + u32(certs, 0)]
    return first


def lokal(path):
    der = zertifikat_aus_signing_block(path)
    fp = hashlib.sha256(der).hexdigest()
    p = subprocess.run(['openssl', 'x509', '-inform', 'DER', '-noout', '-subject'],
                       input=der, capture_output=True)
    if p.returncode != 0:
        fehler('openssl konnte das Zertifikat nicht lesen')
    return p.stdout.decode().strip(), fp


def mit_apksigner(apksigner, path):
    p = subprocess.run([apksigner, 'verify', '--verbose', '--print-certs', path],
                       capture_output=True, text=True)
    print(p.stdout + p.stderr)
    if p.returncode != 0:
        fehler('apksigner verify meldet ungültige Signatur')
    # Format variiert: "Signer #1 certificate DN: ..." bzw. "V2 Signer: certificate DN: ..."
    dns = re.findall(r'certificate DN: (.*)', p.stdout)
    fps = re.findall(r'certificate SHA-256 digest: ([0-9a-fA-F]+)', p.stdout)
    if not dns or not fps:
        fehler('apksigner-Ausgabe enthält kein Zertifikat (DN/SHA-256)')
    if len(set(fps)) != 1:
        fehler(f'mehrere verschiedene Signer-Zertifikate: {sorted(set(fps))}')
    return '; '.join(sorted(set(d.strip() for d in dns))), fps[0]


def main():
    args = sys.argv[1:]
    apksigner = None
    if '--apksigner' in args:
        i = args.index('--apksigner')
        apksigner = args[i + 1]
        del args[i:i + 2]
    if len(args) != 2:
        sys.exit(__doc__)
    apk, erwartet = args
    signaturGeprueft = apksigner is not None
    dn, fp = mit_apksigner(apksigner, apk) if apksigner else lokal(apk)
    print(f'Zertifikat-DN:     {dn}')
    print(f'Zertifikat SHA-256: {fp}')
    print(f'Erwartet SHA-256:   {norm(erwartet)}')
    if 'android debug' in dn.lower():
        fehler('APK ist mit dem DEBUG-Schlüssel signiert (Debug-Fallback im Release-Build, R1-12)!')
    if norm(fp) != norm(erwartet):
        fehler('Zertifikat-Fingerprint weicht vom erwarteten Release-Fingerprint ab!')
    # R3-06: Der lokale Parser liest nur Struktur und Zertifikat. Er darf keine
    # kryptografische Prüfung behaupten — die macht ausschließlich apksigner.
    if signaturGeprueft:
        print('OK: Signatur kryptografisch geprüft (apksigner), kein Debug-Zertifikat, '
              'Fingerprint entspricht dem Release-Schlüssel.')
    else:
        print('OK (nur Struktur): Zertifikat gelesen, kein Debug-Zertifikat, Fingerprint '
              'entspricht dem Release-Schlüssel — die kryptografische Gültigkeit der Signatur '
              'prüft ausschließlich apksigner (hier NICHT geprüft).')


if __name__ == '__main__':
    main()
