"""Create a private TLS identity for a single chosen local IP. Uses system OpenSSL 3."""
from tempfile import TemporaryDirectory
from pathlib import Path
from ipaddress import ip_address,ip_network
import os,sys,subprocess
def make(host,destination):
    ip=ip_address(host)
    if ip.version!=4 or not (str(ip)=='127.0.0.1' or any(ip in ip_network(n) for n in
       ['10.0.0.0/8','192.168.0.0/16','172.16.0.0/12'])): raise ValueError('Local IPv4 only')
    os.umask(0o077)
    root=Path(destination).absolute()
    root.mkdir(exist_ok=False)
    def ssl(*args):subprocess.run(['openssl',*map(str,args)],check=True)
    with TemporaryDirectory(dir=root) as d:
        key,cert=Path(d)/'leaf.key',root/'phone.pem'
        ssl('req','-x509','-newkey','ec','-pkeyopt','ec_paramgen_curve:P-256','-nodes','-days','30',
            '-subj','/CN=Madar','-addext',f'subjectAltName=IP:{ip}','-addext','basicConstraints=critical,CA:FALSE',
            '-addext','extendedKeyUsage=serverAuth','-keyout',key,'-out',cert)
        ssl('verify','-CAfile',cert,'-verify_ip',str(ip),cert)
        ssl('pkcs12','-export','-inkey',key,'-in',cert,'-out',root/'phone.p12')
if __name__=='__main__':make(*sys.argv[1:])
