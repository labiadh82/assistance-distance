import glob, http.client, json, os, re, subprocess, sys, tempfile, time, email
from urllib.parse import urlencode
D = tempfile.mkdtemp(); S = "https://compte.aidorix.com"
env = dict(os.environ, BASE=D + "/c.db", DOSSIER_COURRIELS=D, PORT="15500", PORT_INTERNE="15501")
srv = subprocess.Popen([sys.executable, "comptes.py"], env=env); time.sleep(1)
n = 0
def ok(nom, v):
    global n; n += 1; print("OK " if v else "ECHEC", nom)
    if not v: srv.kill(); sys.exit(1)
def r(m, u, d=None, h=None, port=15500, js=False, ip="1.1.1.1", origine=S):
    c = http.client.HTTPConnection("127.0.0.1", port, timeout=10)
    h = {"X-Forwarded-For": "9.9.9.9, " + ip, **({"Origin": origine} if origine and not js else {}), **(h or {})}
    b = None if d is None else json.dumps(d) if js else urlencode(d)
    c.request(m, u, b, h); x = c.getresponse(); return x.status, x.read().decode(), x
def mails(a=None): return [t for f in sorted(glob.glob(D + "/*.eml")) for t in [email.message_from_file(open(f))] if not a or t["To"] == a]
def lien(a, p): return re.search(p + r"\?j=(\S+)", mails(a)[-1].get_payload(decode=True).decode())[1]
MDP = "une phrase assez longue"
def inscrire(a, nom="Jean", ip="1.1.1.1"): return r("POST", "/inscription", {"nom": nom, "courriel": a, "mdp": MDP}, ip=ip)
def entrer(a, m=MDP, ip="1.1.1.1"):
    x = r("POST", "/connexion", {"courriel": a, "mdp": m}, ip=ip); return x[0], (x[2].getheader("Set-Cookie") or "").split(";")[0], x[1]
def app(a, m=MDP, ip="2.2.2.2"): return json.loads(r("POST", "/api/login", {"username": a, "password": m, "id": "123"}, js=True, ip=ip)[1])
def droit(j): return r("GET", "/", h={"Authorization": "Bearer " + j}, port=15501)[0]
A, T = "patron@ex.com", "tech@ex.com"
ok("mot de passe court refuse", r("POST", "/inscription", {"nom": "Jean", "courriel": T, "mdp": "court"})[0] == 400)
ok("e-mail invalide refuse", r("POST", "/inscription", {"nom": "Jean", "courriel": "a@b\nBcc: x@y.com", "mdp": MDP})[0] == 400)
ok("inscription patron", inscrire(A, "Patron")[0] == 200)
ok("admin impossible avant confirmation", subprocess.run([sys.executable, "comptes.py", "admin", A], env=env, capture_output=True).returncode == 1)
ok("application refusee avant confirmation", "Confirmez" in app(A).get("error", ""))
j = lien(A, "/confirmer"); r("GET", "/confirmer?j=" + j)
ok("ouvrir le lien ne confirme pas tout seul", "Confirmez" in app(A)["error"])
ok("confirmation", r("POST", "/confirmer", {"j": j})[0] == 200)
ok("lien a usage unique", r("POST", "/confirmer", {"j": j})[0] == 400)
ok("admin cree", subprocess.run([sys.executable, "comptes.py", "admin", A], env=env, capture_output=True).returncode == 0)
s, ck, _ = entrer(A); ok("connexion patron", s == 303 and ck)
inscrire(T, "<b>Tech"); ok("nom avec balise refuse", not mails(T))
inscrire(T, "Tech O'Brien"); r("POST", "/confirmer", {"j": lien(T, "/confirmer")})
ok("patron prevenu", "Tech O'Brien" in mails(A)[-1].get_payload(decode=True).decode())
ok("en attente : application refusee", "attente" in app(T)["error"])
s2, ck2, _ = entrer(T); ok("technicien ne voit pas l'administration", r("GET", "/admin", h={"Cookie": ck2})[0] == 404)
ident = re.search(r'tech@ex.com.*?name="id" value="(\d+)"', r("GET", "/admin", h={"Cookie": ck})[1], re.S)[1]
ok("technicien ne peut pas s'accepter", r("POST", "/admin", {"id": ident, "action": "accepter"}, h={"Cookie": ck2})[0] == 404 and "error" in app(T))
ok("autre site refuse", r("POST", "/admin", {"id": ident, "action": "accepter"}, h={"Cookie": ck}, origine="https://pirate.com")[0] == 403 and "error" in app(T))
ok("sans origine refuse", r("POST", "/admin", {"id": ident, "action": "accepter"}, h={"Cookie": ck}, origine=None)[0] == 403)
r("POST", "/admin", {"id": ident, "action": "accepter"}, h={"Cookie": ck})
l = app(T); ok("accepte : application connectee", l.get("type") == "access_token" and l["user"]["display_name"] == "Tech O'Brien")
ok("e-mail d'accord envoye", "accept" in str(email.header.make_header(email.header.decode_header(mails(T)[-1]["Subject"]))))
J = l["access_token"]; H = {"Authorization": "Bearer " + J}
ok("profil", json.loads(r("POST", "/api/currentUser", {}, H, js=True)[1])["name"] == T)
ok("serveur de liaison : oui", droit(J) == 204); ok("faux jeton : non", droit("x" * 43) == 403 and droit("") == 403)
ok("jeton web inutile pour l'application", droit(ck2.split("=", 1)[1]) == 403)
ok("jeton absent de la base", J.encode() not in b"".join(open(f, "rb").read() for f in glob.glob(D + "/c.db*")))
ok("mot de passe absent de la base", MDP.encode() not in b"".join(open(f, "rb").read() for f in glob.glob(D + "/c.db*")))
r("POST", "/admin", {"id": ident, "action": "bloquer"}, h={"Cookie": ck})
ok("bloque : acces coupe tout de suite", droit(J) == 403 and "bloqu" in app(T)["error"])
r("POST", "/oubli", {"courriel": T}); ok("bloque : pas de nouveau mot de passe", "nouveau-mot-de-passe" not in mails(T)[-1].get_payload(decode=True).decode())
r("POST", "/admin", {"id": ident, "action": "accepter"}, h={"Cookie": ck}); J = app(T)["access_token"]
r("POST", "/oubli", {"courriel": T}); k = lien(T, "/nouveau-mot-de-passe")
ok("nouveau mot de passe", r("POST", "/nouveau-mot-de-passe", {"j": k, "mdp": "encore une autre phrase"})[0] == 200)
ok("appareils deconnectes, lien use", droit(J) == 403 and r("POST", "/nouveau-mot-de-passe", {"j": k, "mdp": MDP})[0] == 400)
ok("ancien mot de passe refuse", "error" in app(T)); J = app(T, "encore une autre phrase")["access_token"]
r("POST", "/api/logout", {}, {"Authorization": "Bearer " + J}, js=True); ok("deconnexion", droit(J) == 403)
a = inscrire("inconnu@ex.com", ip="3.3.3.3")[1]; b = inscrire(T, ip="3.3.3.3")[1]; ok("ne revele pas les comptes existants", a == b)
for _ in range(9): x = app(A, "faux mot de passe", ip="4.4.4.4")
ok("essais limites", "Trop" in x["error"])
ok("corps trop gros", r("POST", "/inscription", {"nom": "a" * 20000})[0] == 413)
ok("JSON invalide", r("POST", "/api/login", [1], js=True)[0] == 400)
srv.kill(); print(n, "tests OK")
