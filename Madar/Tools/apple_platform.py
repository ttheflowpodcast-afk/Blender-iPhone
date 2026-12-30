"""Reject accidental device/simulator or host mixups in Apple dependency archives."""
import mmap
from pathlib import Path
import struct
import sys

def objects(data):
    if data[:8] != b'!<arch>\n':
        yield 0
        return
    offset=8
    while offset+60<=len(data):
        name=data[offset:offset+16].strip()
        length=int(data[offset+48:offset+58].strip())
        data_start=offset+60
        adjustment=int(name[3:]) if name.startswith(b'#1/') else 0
        if data[data_start+adjustment:data_start+adjustment+4]==b'\xcf\xfa\xed\xfe':
            yield data_start+adjustment
        offset=data_start+length+(length%2)

def verify(path, platform):
    count=0
    with path.open('rb') as f, mmap.mmap(f.fileno(),0,access=mmap.ACCESS_READ) as data:
        for pos in objects(data):
            magic,cpu,_,_,n,size,_,_=struct.unpack_from('<8I',data,pos)
            if (magic,cpu)!=(0xfeedfacf,0x100000c):
                raise ValueError(f'{path}: expected thin arm64 Mach-O')
            cursor=pos+32
            seen=[]
            for _ in range(n):
                cmd,length=struct.unpack_from('<2I',data,cursor)
                if length<8 or cursor+length>pos+32+size:
                    raise ValueError(str(path))
                if cmd==0x32:
                    seen.append(struct.unpack_from('<I',data,cursor+8)[0])
                if cmd==0x25:
                    seen.append(2)
                cursor+=length
            if seen!=[platform]:
                raise ValueError(f'{path} platform {seen} does not match {platform}')
            count+=1
    if not count:
        raise ValueError(f'No Mach-O objects in {path}')
    return count

if __name__=='__main__':
    root=Path(sys.argv[1])
    expected=int(sys.argv[2])
    files=[root/'python/lib/libpython3.11.a']
    files += [root/(name+'/lib/lib'+lib+'.a') for name,lib in
              [('ssl','ssl'),('ssl','crypto'),('ffi','ffi'),('sqlite','sqlite3'),('lzma','lzma'),('bzip2','bz2')]]
    for p in files:
        print(p,verify(p,expected))
