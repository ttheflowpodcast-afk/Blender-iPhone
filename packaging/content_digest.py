"""Compare uncompressed IPA contents independently of archive timestamps."""
import hashlib
import sys
import zipfile

digest = hashlib.sha256()
with zipfile.ZipFile(sys.argv[1]) as archive:
    for item in sorted(archive.infolist(), key=lambda i: i.filename):
        digest.update(item.filename.encode() + b'\0')
        digest.update(item.external_attr.to_bytes(4, 'big'))
        with archive.open(item) as stream:
            digest.update(hashlib.file_digest(stream, 'sha256').digest())
print(digest.hexdigest())
