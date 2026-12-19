"""Real loopback HTTP requests. All keys and SQLite files are disposable."""
from concurrent.futures import ThreadPoolExecutor
import json
import secrets
import sqlite3
import threading
import unittest
import urllib.request
import urllib.error
from unittest.mock import patch

import cloud
import test_cloud


class SocialTest(unittest.TestCase):
    setUp = test_cloud.CloudTest.setUp
    tearDown = test_cloud.CloudTest.tearDown
    query = test_cloud.CloudTest.query

    def request(self, key, action, device="1"*32, **kwargs):
        headers = {"Content-Type":"application/json"}
        if key:
            headers["Authorization"] = "Bearer "+key
        path = cloud.SOCIAL if action != "redeem" else cloud.PAIR
        body = json.dumps(dict(action=action,device=device,**kwargs)).encode()
        req = urllib.request.Request("http://127.0.0.1:%s%s"%(self.server.server_port,path), body, headers)
        try:
            r = urllib.request.urlopen(req,timeout=4)
        except urllib.error.HTTPError as ex:
            r = ex
        with r:
            return r.status, json.loads(r.read() or "{}")

    def call(self, key, action="poll", **args):
        status, data = self.request(key,action,**args)
        self.assertEqual(status,200,data.get("error"))
        return data

    def pilot(self,name):
        key=secrets.token_hex(32)
        self.assertEqual(self.query(0,test_cloud.save(10),key)[0],200)
        return key,self.call(key,"enroll",name=name)["self"]["id"]

    def friends(self):
        a,x=self.pilot("Пилот А")
        b,y=self.pilot("Второй")
        self.call(a,"request",target=y)
        self.call(b,"accept",target=x)
        return a,x,b,y

    def account(self, action, key=None, **data):
        headers = {"Content-Type":"application/json"}
        if key:
            headers["Authorization"] = "Bearer " + key
        body = json.dumps(dict(action=action,**data)).encode()
        url = f"http://127.0.0.1:{self.server.server_port}{cloud.ACCOUNT}"
        try:
            r = urllib.request.urlopen(urllib.request.Request(url,body,headers),timeout=10)
        except urllib.error.HTTPError as ex:
            r = ex
        with r:
            self.assertIn("no-store", r.headers["Cache-Control"])
            return r.status, json.loads(r.read() or "{}")

    def test_password_after_restart(self):
        a,x,b,y = self.friends()
        password = "гоночный пилот " + secrets.token_hex(8)
        login = "личный_логин"
        self.assertEqual(self.account("info",a),(200,{"login":"","owner":True}))
        self.assertEqual(self.account("setup",a,login=login.upper(),password=password)[0],200)
        # Re-open the on-disk database, without any transient pairing state.
        self.server.shutdown()
        self.thread.join()
        self.server.server_close()
        self.server = cloud.Server(self.path)
        self.thread = threading.Thread(target=self.server.serve_forever,daemon=True)
        self.thread.start()
        self.assertEqual(self.account("info",a)[1]["login"],login)
        status, response = self.account("login",login=" "+login+" ",password=password)
        self.assertEqual(status,200)
        token = response["key"]
        self.assertTrue(token!=a and cloud.HEX.fullmatch(token))
        self.assertFalse(self.account("info",token)[1]["owner"])
        self.assertEqual(self.query(key=token),(200,1,test_cloud.save(10)))
        self.assertEqual(self.call(token)["self"]["id"],x)
        self.assertEqual(self.call(token)["friends"][0]["id"],y)
        self.assertNotIn(login,json.dumps(self.call(b),ensure_ascii=False))
        self.assertEqual(self.query(1,test_cloud.save(92),key=token)[0],200)
        self.assertEqual(self.query(key=a),(200,2,test_cloud.save(92)))
        self.assertEqual(self.query(1,test_cloud.save(93),key=a)[0],409)
        self.assertEqual(self.query(key=b),(200,1,test_cloud.save(10)))
        for f in self.path.parent.glob("db*"):
            data = f.read_bytes()
            for secret in (a,token,password):
                self.assertTrue(secret.encode() not in data)

    def test_password_change_and_recovery(self):
        a,_ = self.pilot("Ana")
        login = "ana_1"
        old, fresh = secrets.token_hex(15), secrets.token_hex(16)
        self.assertEqual(self.account("setup",a,login=login,password=old)[0],200)
        one,two = [self.account("login",login=login,password=old)[1]["key"] for _ in range(2)]
        code = self.call(one,"pair")["code"]
        self.assertEqual(self.account("reset",one,password=fresh)[0],409)
        self.assertEqual(self.account("change",one,current=fresh,password=fresh)[1]["error"],"bad_current")
        self.assertEqual(self.account("change",one,current=old,password=fresh)[0],200)
        self.assertEqual(self.request(None,"redeem",code=code)[0],409)
        for key in (one,a):
            self.assertEqual(self.query(key=key)[0],200)
        self.assertEqual(self.query(key=two)[0],401)
        self.assertEqual(self.query(0,test_cloud.save(1),key=two)[0],401)
        self.assertEqual(self.request(two,"poll")[0],401)
        self.assertEqual(self.account("login",login=login,password=old)[0],409)
        self.assertEqual(self.account("login",login=login,password=fresh)[0],200)
        self.assertEqual(self.account("reset",a,password=old)[0],200)
        self.assertEqual(self.query(key=one)[0],401)
        self.assertEqual(self.query(key=a)[0],200)

    def test_account_setup_race_and_validation(self):
        login, password = "pilot.7", secrets.token_hex(14)
        self.assertEqual(self.account("setup",login=login,password=password)[0],401)
        self.assertEqual(self.account("setup",self.key,login=login,password=password)[1]["error"],"missing")
        a,_ = self.pilot("A")
        b,_ = self.pilot("B")
        self.assertEqual(self.account("setup",a,login=login,password="short")[1]["error"],"weak_password")
        self.assertEqual(self.account("setup",a,login="not valid",password=password)[1]["error"],"bad_login")
        with ThreadPoolExecutor(max_workers=2) as pool:
            result = list(pool.map(lambda key:self.account("setup",key,login=login,password=password), (a,b)))
        self.assertEqual(sorted(r[0] for r in result),[200,409])
        owner, other = (a,b) if result[0][0]==200 else (b,a)
        self.assertEqual(self.account("info",other)[1]["login"],"")
        self.assertEqual(self.account("setup",owner,login="another",password=password)[1]["error"],"already_setup")
        invalid = self.account("login",login=login,password=password+"x")
        self.assertEqual(invalid,(409,{"error":"bad_credentials"}))
        self.assertEqual(self.account("login",login="unknown",password=password),invalid)
        for _ in range(5):
            self.assertEqual(self.account("login",login=login,password="bad")[0],409)
        self.assertEqual(self.account("login",login=login,password=password)[0],429)

    def test_device_login_once(self):
        self.assertEqual(self.request(None,"poll")[0],401)
        self.assertEqual(self.request(self.key,"pair")[1]["error"],"missing")
        self.query(0,test_cloud.save(54))
        old=self.call(self.key,"pair",name="A")["code"]
        fresh=self.call(self.key,"pair",name="Ana")["code"]
        self.assertTrue(self.call(self.key,checking_pair=True)["pair_active"])
        self.assertFalse(self.call(self.key,device="2"*32,checking_pair=True)["pair_active"])
        self.assertEqual(self.request(None,"redeem",code=old)[0],409)
        with ThreadPoolExecutor(max_workers=2) as pool:
            replies=list(pool.map(lambda _:self.request(None,"redeem",code=fresh),range(2)))
        self.assertEqual(sorted(x[0] for x in replies),[200,409])
        data=next(x[1] for x in replies if x[0]==200)
        self.assertTrue(data["key"]==self.key and data["name"]=="Ana")
        self.assertFalse(self.call(self.key,checking_pair=True)["pair_active"])
        self.assertEqual(self.query(key=data["key"])[0],200)
        self.assertFalse(self.call(self.key)["registered"])
        new=self.call(self.key,"pair")["code"]
        self.call(self.key,"cancel_pair")
        self.assertEqual(self.request(None,"redeem",code=new)[0],409)
        expiring=self.call(self.key,"pair")["code"]
        with patch("cloud.time.monotonic",return_value=cloud.time.monotonic()+181):
            self.assertEqual(self.request(None,"redeem",code=expiring)[0],409)
        for f in self.path.parent.glob("db*"):
            self.assertNotIn(self.key.encode(),f.read_bytes())
            self.assertNotIn(fresh.encode(),f.read_bytes())

    def test_consent_privacy(self):
        a,x=self.pilot("Пилот А")
        b,y=self.pilot("B")
        self.assertEqual(self.call(b,"search",query="пилот а")["matches"],[{"name":"Пилот А","id":x}])
        self.assertEqual(self.call(a,"search",query="MT-"+y[:4]+"-"+y[4:])["matches"][0]["id"],y)
        self.assertEqual(self.request(a,"invite",target=y,room="ABCDEFGH")[0],409)
        self.assertEqual(self.request(a,"request",target=x)[0],409)
        self.call(a,"request",target=y)
        self.assertEqual(self.request(a,"accept",target=y)[0],409)
        self.assertEqual(len(self.call(a,"request",target=y)["outgoing"]),1)
        self.assertFalse(self.call(b)["friends"])
        self.assertNotIn("online",self.call(b)["incoming"][0])
        self.call(b,"decline",target=x)
        self.assertFalse(self.call(a)["outgoing"])
        self.call(b,"request",target=x)
        self.call(b,"cancel",target=x)
        self.assertFalse(self.call(a)["incoming"])
        self.assertEqual(self.request(a,"rename",name="")[0],409)
        self.assertEqual(self.request(a,"poll",room="wss://evil.test")[0],409)
        self.assertEqual(self.request(a,"poll",room={})[0],409)
        self.assertEqual(self.request(a,"search",query=[])[0],409)

    def test_presence_devices_and_graph(self):
        a,x,b,y=self.friends()
        self.assertTrue(self.call(b)["friends"][0]["online"])
        self.call(a,"rename",device="2"*32,name="На другом ПК")
        self.call(a,"offline")
        self.assertTrue(self.call(b)["friends"][0]["online"])
        with patch("cloud.time.monotonic",return_value=cloud.time.monotonic()+37):
            view=self.call(b)
            self.assertFalse(view["friends"][0]["online"])
            self.assertEqual(view["friends"][0]["name"],"На другом ПК")
        self.server.social=cloud.Social(self.path)
        self.assertEqual(self.call(a)["friends"][0]["id"],y)
        self.call(a,"block",target=y)
        self.assertFalse(self.call(b)["friends"])
        self.assertFalse(self.call(b,"search",query=x)["matches"])
        self.assertEqual(self.request(b,"request",target=x)[0],409)
        self.call(a,"unblock",target=y)
        self.call(b,"request",target=x)
        self.assertEqual(self.call(a,"request",target=y)["friends"][0]["id"],y)
        self.call(b,"remove",target=x)
        self.assertFalse(self.call(a)["friends"])
        self.assertNotIn(a,json.dumps(view))

    def test_invites(self):
        a,x,b,y=self.friends()
        c,z=self.pilot("C")
        rid="V-ABCDEF"
        self.call(a,"invite",room=rid,target=y,track="blackstone-valley")
        self.assertFalse(self.call(c)["invites"])
        view=self.call(b)
        invite=view["invites"][0]["invite"]
        self.assertNotIn(rid,json.dumps(view))
        self.assertTrue(view["invites"][0]["valley"])
        self.assertEqual(self.request(c,"join",target=x,invite=invite)[0],409)
        self.assertEqual(self.request(b,"join",target=x,invite="old")[0],409)
        self.assertEqual(self.request(b,"join",room="ABCDEFGH",target=x,invite=invite)[0],409)
        self.assertEqual(self.call(b,"join",target=x,invite=invite)["join"]["room"],rid)
        self.assertEqual(self.request(b,"join",target=x,invite=invite)[0],409)
        # A map change must not inherit the previous room's anti-spam window.
        self.call(a,"invite",room="ABCDEFGH",target=y,track="apex-park")
        latest=self.call(b)["invites"][0]
        self.assertNotEqual(latest["invite"],invite)
        self.assertFalse(latest["valley"])
        self.assertEqual(self.request(a,"invite",room="ABCDEFGH",target=y)[1]["error"],"slow")
        self.call(b,"dismiss",target=x,invite=latest["invite"])
        self.call(b,"invite",room="ABCDEFGH",track="apex-park",target=x)
        new=self.call(a)["invites"][0]
        self.assertFalse(new["valley"])
        self.call(b,"poll",room="")
        self.assertEqual(self.request(a,"join",target=y,invite=new["invite"])[0],409)

    def test_expiry_withdraw_and_dismiss(self):
        a,x,b,y=self.friends()
        room="ABCDEFGH"
        now=cloud.time.monotonic()
        for offset in range(4):
            with patch("cloud.time.monotonic",return_value=now+offset*12):
                sent=self.call(a,"invite",target=y,room=room)["friends"][0]["sent"]
                if offset==0:
                    self.call(a,"withdraw",room=room,target=y,invite=sent)
                elif offset==1:
                    self.call(b,"dismiss",target=x,invite=sent)
                elif offset==2:
                    self.call(a,"offline")
                else:
                    for tick in range(30,210,30):
                        with patch("cloud.time.monotonic",return_value=now+offset*12+tick):
                            self.call(a,room=room)
                self.assertFalse(self.call(b)["invites"])

    def test_rate(self):
        for i in range(8):
            self.assertEqual(self.request(None,"redeem",code="invalid")[0],409)
        self.assertEqual(self.request(None,"redeem",code="invalid")[0],429)


if __name__=="__main__":
    unittest.main()
