from pathlib import Path
import tempfile, unittest, os, sys
from unittest.mock import patch
s=(Path(__file__).resolve().parents[1] / 'public' / 'ssh').read_text().split("<<'PY'\n",1)[1].rsplit('\nPY',1)[0]
ns={'__name__':'ssh_manager_test'}; exec(compile(s,'ssh-manager.sh','exec'),ns)
parse=ns['parse_ports']; scan=ns['scan']; plan=ns['port_plan']; Error=ns['Error']
class Test(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory(); self.root=Path(self.tmp.name); self.main=self.root/'sshd_config'; self.d=self.root/'sshd_config.d'; self.d.mkdir(); self.managed=self.d/'00-ssh-manager-ports.conf'
        self.main.write_text(f'Include {self.d}/*.conf\n#Port 22\nPasswordAuthentication yes\n')
    def tearDown(self): self.tmp.cleanup()
    def get(self,p):
        f,s,d=scan(self.main); return plan(f,s,d,p,self.main,self.managed)
    def write(self,changes):
        for p,v in changes.items(): p.write_text(v)
    def test_parse(self):
        for i,o in [(' ',[]),('21444',[21444]),('22，21445, 21444',[22,21444,21445]),('22,22,00022',[22]),('1,65535',[1,65535])]: self.assertEqual(parse(i),o)
        for i in ['0','65536','22,,21445','22,','-1','22 21445','foo','，']:
            with self.assertRaises(Error): parse(i)
    def test_no_explicit_port(self):
        c,p=self.get([21444]); self.assertEqual(p,self.main); self.assertIn('Port 21444\n',c[p]); self.assertFalse(self.managed.exists())
    def test_debian11_single(self):
        self.main.write_text('Port 21444\nPasswordAuthentication no\n'); c,p=self.get([21444,21445]); self.assertEqual(p,self.main); self.assertEqual(c[p],'Port 21444\nPort 21445\nPasswordAuthentication no\n'); self.write(c); self.assertEqual(self.get([21444,21445])[0],{})
    def test_debian13_multi(self):
        self.main.write_text(self.main.read_text()+'Port 22\n'); sub=self.d/'00-ly-ssh.conf'; sub.write_text('Port 21445\nPermitRootLogin prohibit-password\n'); c,p=self.get([21445]); self.assertEqual(p,self.managed); self.assertIn('# SSH Manager: Port 22',c[self.main]); self.assertIn('# SSH Manager: Port 21445',c[sub]); self.assertIn('PermitRootLogin prohibit-password',c[sub]); self.write(c); c,p=self.get([21444,21445]); self.assertEqual(set(c),{self.managed}); self.write(c); self.assertEqual(self.get([21444,21445])[0],{})
    def test_single_include(self):
        sub=self.d/'00-ly-ssh.conf'; sub.write_text('Port 21445\n'); c,p=self.get([21444]); self.assertEqual(set(c),{sub}); self.assertEqual(p,sub)
    def test_unloaded_ignored(self):
        (self.d/'old.bak').write_text('Port 22\n'); c,p=self.get([21444]); self.assertEqual(set(c),{self.main})
    def test_new_conflict(self):
        self.managed.write_text(ns['MARK']+'Port 21445\n'); self.main.write_text(self.main.read_text()+'Port 22\n'); c,p=self.get([21444]); self.assertEqual(p,self.managed); self.assertEqual(set(c),{self.main,self.managed})
    def test_custom_listen_refuse(self):
        self.main.write_text('Port 22\nListenAddress 127.0.0.1:22\n'); self.assertRaises(Error,self.get,[21444])
    def test_match_port_refuse(self):
        self.main.write_text('Port 22\nMatch LocalPort 22\n PasswordAuthentication yes\n'); self.assertRaises(Error,self.get,[21444])
    def test_nested(self):
        sub=self.d/'a.conf'; other=self.root/'nested'; other.write_text('pOrT=21445\n'); sub.write_text(f'Include {other}\n'); c,p=self.get([21444]); self.assertEqual(p,other)
    def test_auth_idempotent(self):
        f=ns['auth_plan']; c=f(self.main.read_text(),'sshd'); self.assertEqual(c,f(c,'sshd')); self.assertTrue(c.startswith('# BEGIN SSH MANAGER AUTH\n')); self.assertIn('ChallengeResponseAuthentication no',c)
    def test_default_yes(self):
        old=ns['ask']; ns['ask']=lambda *a:''
        try: self.assertTrue(ns['yes']('')); self.assertFalse(ns['yes']('',False))
        finally: ns['ask']=old
    def test_socket_apply(self):
        calls=[]; oldrun=ns['run']; oldactive=ns['active']; ns['run']=lambda *a,**k:calls.append(a); ns['active']=lambda u:True
        try: ns['apply']('/usr/sbin/sshd',True,'ssh.service',True); self.assertEqual(calls,[('/usr/sbin/sshd','-t'),('systemctl','daemon-reload'),('systemctl','stop','ssh.service','ssh.socket'),('systemctl','start','ssh.socket')])
        finally: ns['run']=oldrun; ns['active']=oldactive
    def test_service_apply(self):
        calls=[]; oldrun=ns['run']; oldactive=ns['active']; ns['run']=lambda *a,**k:calls.append(a); ns['active']=lambda u:True
        try: ns['apply']('/usr/sbin/sshd',False,'ssh.service',True); self.assertEqual(calls,[('/usr/sbin/sshd','-t'),('systemctl','reload','ssh.service')])
        finally: ns['run']=oldrun; ns['active']=oldactive
    def test_socket_auth_no_socket_restart(self):
        calls=[]; oldrun=ns['run']; oldactive=ns['active']; ns['run']=lambda *a,**k:calls.append(a); ns['active']=lambda u:True
        try: ns['apply']('/usr/sbin/sshd',True,'ssh.service',False); self.assertEqual(calls,[('/usr/sbin/sshd','-t'),('systemctl','reload','ssh.service')])
        finally: ns['run']=oldrun; ns['active']=oldactive
    def test_transaction(self):
        p=self.root/'original'; q=self.root/'new'; p.write_text('old'); real_mkdtemp=tempfile.mkdtemp
        with patch.object(tempfile, 'mkdtemp', side_effect=lambda **kw: real_mkdtemp(prefix=kw.get('prefix'), dir=self.root)):
            t=ns['Transaction']()
        backup=t.dir
        try:
            t.write(p,'new'); t.write(q,'create'); t.write(p,'newer'); t.restore(); self.assertEqual(p.read_text(),'old'); self.assertFalse(q.exists())
        finally: ns['shutil'].rmtree(backup)
if __name__=='__main__': unittest.main(verbosity=2)
