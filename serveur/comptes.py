"""Comptes Aidorix : inscription, confirmation par e-mail, accord de l'administrateur, connexion depuis l'application.

Un compte sert a controler un ordinateur ou a organiser une reunion. Etats : nouveau (e-mail a confirmer),
attente (accord a donner), actif, refuse, bloque. Bibliotheque standard seulement.
Mots de passe : scrypt. Jetons et liens : seul leur SHA-256 est garde.
"""
import hashlib, hmac, html, json, os, re, secrets, smtplib, sqlite3, sys, threading, time
from email.message import EmailMessage
from http.cookies import SimpleCookie
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlsplit

SITE = os.environ.get("SITE", "https://compte.aidorix.com")
BASE = os.environ.get("BASE", "comptes.db")
PORT = int(os.environ.get("PORT", "14500"))
PORT_INTERNE = int(os.environ.get("PORT_INTERNE", "14501"))
ECOUTE = os.environ.get("ECOUTE", "127.0.0.1")
JOUR = 86400
DUREE = {"confirmer": JOUR, "reinitialiser": 3600, "app": 90 * JOUR, "web": 12 * 3600}
ESSAIS, FENETRE = 8, 900
TAILLE_MAX = 32768
COURRIEL = re.compile(r"[A-Za-z0-9._%+-]{1,64}@(?:[A-Za-z0-9-]{1,63}\.)+[A-Za-z]{2,24}")
VITRINE = "https://aidorix.com"
SUJETS = {"panne": "Une panne", "question": "Une question", "entreprise": "Une entreprise", "abus": "Un abus à signaler"}
MESSAGES_PAR_JOUR, GARDE_MESSAGES = 40, 180 * JOUR
ETATS = {"nouveau": "E-mail à confirmer", "attente": "En attente", "actif": "Accepté", "refuse": "Refusé", "bloque": "Bloqué"}

verrou = threading.RLock()
compteurs = {}


def ouvrir():
    b = sqlite3.connect(BASE, check_same_thread=False, isolation_level=None)
    b.row_factory = sqlite3.Row
    b.executescript("""PRAGMA journal_mode=WAL; PRAGMA foreign_keys=ON;
    CREATE TABLE IF NOT EXISTS comptes(id INTEGER PRIMARY KEY, courriel TEXT UNIQUE NOT NULL, nom TEXT NOT NULL,
      societe TEXT NOT NULL DEFAULT '', secret TEXT NOT NULL, etat TEXT NOT NULL DEFAULT 'nouveau',
      admin INTEGER NOT NULL DEFAULT 0, cree INTEGER NOT NULL);
    CREATE TABLE IF NOT EXISTS jetons(empreinte TEXT PRIMARY KEY, compte INTEGER NOT NULL REFERENCES comptes(id) ON DELETE CASCADE,
      usage TEXT NOT NULL, appareil TEXT NOT NULL DEFAULT '', expire INTEGER NOT NULL);
    CREATE TABLE IF NOT EXISTS journal(quand INTEGER NOT NULL, action TEXT NOT NULL, compte INTEGER, par INTEGER);
    CREATE TABLE IF NOT EXISTS messages(id INTEGER PRIMARY KEY, nom TEXT NOT NULL, courriel TEXT NOT NULL, sujet TEXT NOT NULL,
      identifiant TEXT NOT NULL DEFAULT '', texte TEXT NOT NULL, cree INTEGER NOT NULL);""")
    return b


db = None


def q(sql, *a):
    with verrou:
        return db.execute(sql, a).fetchall()


def un(sql, *a):
    r = q(sql, *a)
    return r[0] if r else None


def journal(action, compte=None, par=None):
    q("INSERT INTO journal VALUES(?,?,?,?)", int(time.time()), action, compte, par)


def hacher(mdp, sel=None):
    sel = sel or secrets.token_bytes(16)
    return sel.hex() + "$" + hashlib.scrypt(mdp.encode(), salt=sel, n=2**15, r=8, p=1, maxmem=2**26).hex()


FAUX = hacher("x")


def bon_mdp(mdp, garde):
    return hmac.compare_digest(hacher(mdp, bytes.fromhex(garde.split("$")[0])), garde)


def empreinte(jeton):
    return hashlib.sha256(jeton.encode()).hexdigest()


def creer_jeton(compte, usage, appareil=""):
    j = secrets.token_urlsafe(32)
    if usage in ("confirmer", "reinitialiser"):
        q("DELETE FROM jetons WHERE compte=? AND usage=?", compte, usage)
    q("DELETE FROM jetons WHERE expire<?", int(time.time()))
    q("INSERT INTO jetons VALUES(?,?,?,?,?)", empreinte(j), compte, usage, appareil[:120], int(time.time()) + DUREE[usage])
    return j


def compte_du_jeton(jeton, usage):
    if not jeton or len(jeton) > 100:
        return None
    return un("SELECT c.* FROM jetons j JOIN comptes c ON c.id=j.compte WHERE j.empreinte=? AND j.usage=? AND j.expire>?",
              empreinte(jeton), usage, int(time.time()))


def trop(cle, maxi=ESSAIS, compter=True):
    """Limite les essais par adresse et par compte."""
    maintenant = time.time()
    with verrou:
        if len(compteurs) > 20000:
            for k in [k for k, v in compteurs.items() if v[-1] < maintenant - FENETRE]:
                del compteurs[k]
        l = [t for t in compteurs.get(cle, []) if t > maintenant - FENETRE]
        depasse = len(l) >= maxi
        if compter and not depasse:
            l.append(maintenant)
        if l:
            compteurs[cle] = l
        return depasse


def envoyer(a, sujet, texte, repondre_a=None):
    m = EmailMessage()
    if repondre_a:
        m["Reply-To"] = repondre_a
    m["From"] = os.environ.get("EXPEDITEUR", "Aidorix <contact@aidorix.com>")
    m["To"], m["Subject"] = a, sujet
    m.set_content(texte + "\n\nAidorix\nhttps://aidorix.com\n")
    hote = os.environ.get("SMTP_HOTE")

    def travail():
        try:
            if not hote:
                dossier = os.environ.get("DOSSIER_COURRIELS")
                if dossier:
                    with open(os.path.join(dossier, f"{time.time_ns()}.eml"), "wb") as f:
                        f.write(bytes(m))
                else:
                    print("courriel non envoye : SMTP_HOTE absent", file=sys.stderr)
                return
            with smtplib.SMTP(hote, int(os.environ.get("SMTP_PORT", "587")), timeout=20) as s:
                s.starttls(context=__import__("ssl").create_default_context())
                s.login(os.environ["SMTP_UTILISATEUR"], os.environ["SMTP_MOT_DE_PASSE"])
                s.send_message(m)
        except Exception as e:
            print("courriel en echec :", type(e).__name__, file=sys.stderr)
    if hote:
        threading.Thread(target=travail, daemon=True).start()
    else:
        travail()


def lien_confirmation(c):
    envoyer(c["courriel"], "Confirmez votre adresse e-mail", f"Bonjour {c['nom']},\n\nPour confirmer votre adresse, ouvrez ce lien dans les 24 heures :\n"
            f"{SITE}/confirmer?j={creer_jeton(c['id'], 'confirmer')}\n\nSi vous n'avez pas demandé de compte Aidorix, ignorez ce message.")


CSS = """body{margin:0;background:#0b1626;font:17px/1.6 Inter,system-ui,sans-serif;color:#33465c}main{width:min(30rem,100% - 2rem);margin:3rem auto;background:#fff;border-radius:14px;padding:2rem}
main.large{width:min(62rem,100% - 2rem)}h1{font-size:1.7rem;line-height:1.2;color:#0b1626;margin:0 0 1rem}label{display:block;margin:1rem 0 .3rem;color:#0b1626;font-weight:600}
input{width:100%;box-sizing:border-box;font:inherit;padding:.65rem .8rem;border:1px solid #8fa2b5;border-radius:8px}button{font:600 1rem Inter,system-ui,sans-serif;background:#22c58b;color:#0b1626;border:0;border-radius:8px;padding:.75rem 1.2rem;margin-top:1.3rem;cursor:pointer}
button.s{background:#e4eaf0}a{color:#0a7559}.erreur{background:#fdecea;color:#8c1d13;padding:.7rem 1rem;border-radius:8px}:focus-visible{outline:3px solid #22c58b;outline-offset:2px}img{display:block;height:34px;margin:2.2rem auto 0}
table{border-collapse:collapse;width:100%}td,th{text-align:left;padding:.7rem .5rem;border-bottom:1px solid #e2e8f0;vertical-align:top}td form{display:inline}td button{margin:0 .3rem .3rem 0;padding:.45rem .8rem}.t{overflow-x:auto}small{color:#5b6d80}article{border-top:1px solid #e2e8f0;padding:1.2rem 0}h2{font-size:1.1rem;color:#0b1626;margin:0}.msg{white-space:pre-wrap;overflow-wrap:anywhere}p a{padding-block:.6rem}p{overflow-wrap:break-word}
@media(max-width:700px){main{margin:1.5rem auto;padding:1.4rem}thead{display:none}table,tbody,tr,td{display:block}tr{border-bottom:1px solid #e2e8f0;padding:.9rem 0}td{border:0;padding:.1rem 0;overflow-wrap:anywhere}td:nth-child(3)::before{content:"Demandé le "}td:nth-child(4){font-weight:600;color:#0b1626}td form{display:inline-block}td button{margin:.6rem .5rem 0 0;padding:.75rem 1.3rem}td br+small:empty{display:none}form>button{width:100%}td form>button{width:auto}}"""
e = html.escape


def champ(nom, libelle, type_="text", plus=""):
    return f'<label for="{nom}">{libelle}</label><input id="{nom}" name="{nom}" type="{type_}" required {plus}>'


def formulaire(action, champs, bouton):
    return f'<form method="post" action="{action}">{champs}<button>{bouton}</button></form>'


MDP = champ("mdp", "Mot de passe (12 caractères ou plus)", "password", 'minlength="12" maxlength="200" autocomplete="new-password"')
F_INSCRIPTION = "<p>Le compte sert à dépanner un ordinateur ou à organiser une réunion. Pour être dépanné ou rejoindre une réunion, vous n'en avez pas besoin.</p>" + formulaire(
    "/inscription", champ("nom", "Votre nom", plus='maxlength="80" autocomplete="name"') + champ("courriel", "E-mail", "email", 'maxlength="150" autocomplete="email"')
    + '<label for="societe">Société (facultatif)</label><input id="societe" name="societe" maxlength="80" autocomplete="organization">' + MDP, "Créer un compte") + '<p><a href="/connexion">J’ai déjà un compte</a></p>'
F_CONNEXION = formulaire("/connexion", champ("courriel", "E-mail", "email", 'autocomplete="username"') + champ("mdp", "Mot de passe", "password", 'autocomplete="current-password"'), "Se connecter") + '<p><a href="/oubli">Mot de passe oublié</a><br><a href="/inscription">Créer un compte</a></p>'
F_OUBLI = "<p>Nous vous enverrons un lien pour en choisir un nouveau.</p>" + formulaire("/oubli", champ("courriel", "E-mail", "email", 'autocomplete="email"'), "Envoyer le lien")


class Serveur(ThreadingHTTPServer):
    daemon_threads = True


class Page(BaseHTTPRequestHandler):
    server_version, sys_version, timeout = "Aidorix", "", 20
    protocol_version = "HTTP/1.1"

    def log_message(self, *a):
        pass

    def ip(self):
        # Traefik ajoute l'adresse reelle en dernier ; ce qui precede peut etre invente par le visiteur.
        return (self.headers.get("X-Forwarded-For") or self.client_address[0]).split(",")[-1].strip()[:45]

    def repondre(self, code, corps, type_, plus=()):
        b = corps.encode()
        self.send_response(code)
        for k, v in (("Content-Type", type_), ("Content-Length", str(len(b))), ("Cache-Control", "no-store"), ("X-Content-Type-Options", "nosniff"),
                     ("Referrer-Policy", "same-origin"), ("X-Frame-Options", "DENY"), ("Strict-Transport-Security", "max-age=31536000"),
                     ("Content-Security-Policy", "default-src 'none'; style-src 'unsafe-inline'; img-src https://aidorix.com; form-action 'self'; frame-ancestors 'none'; base-uri 'none'"), *plus):
            self.send_header(k, v)
        self.end_headers()
        self.wfile.write(b)

    def page(self, titre, corps, code=200, erreur="", large=False, plus=()):
        err = f'<p class="erreur" role="alert">{e(erreur)}</p>' if erreur else ""
        self.repondre(code, f'<!doctype html><html lang="fr"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><meta name="robots" content="noindex"><title>{e(titre)} | Aidorix</title><style>{CSS}</style>'
                      f'<a href="https://aidorix.com"><img src="https://aidorix.com/assets/logo.svg" alt="Aidorix"></a><main{" class=large" if large else ""}><h1>{e(titre)}</h1>{err}{corps}</main></html>', "text/html; charset=utf-8", plus)

    def js(self, objet, code=200, plus=()):
        self.repondre(code, json.dumps(objet, ensure_ascii=False), "application/json; charset=utf-8", plus)

    def aller(self, ou, plus=()):
        self.repondre(303, "", "text/plain", (("Location", ou), *plus))

    def session(self):
        try:
            m = SimpleCookie(self.headers.get("Cookie", "")).get("__Host-session")
        except Exception:
            return None, None
        return (compte_du_jeton(m.value, "web"), m.value) if m else (None, None)

    def do_GET(self):
        u = urlsplit(self.path)
        p = {k: v[0] for k, v in parse_qs(u.query).items()}
        if u.path == "/sante":
            return self.repondre(200, "ok", "text/plain")
        if u.path == "/api/login-options":
            return self.js([])
        if u.path == "/inscription":
            return self.page("Créer un compte", F_INSCRIPTION)
        if u.path == "/connexion":
            return self.page("Se connecter", F_CONNEXION)
        if u.path == "/oubli":
            return self.page("Mot de passe oublié", F_OUBLI)
        if u.path == "/confirmer":
            # Un bouton, car certains logiciels de messagerie ouvrent les liens tout seuls.
            return self.page("Confirmer votre adresse", formulaire("/confirmer", f'<input type="hidden" name="j" value="{e(p.get("j", ""))}">', "Confirmer mon adresse"))
        if u.path == "/nouveau-mot-de-passe":
            return self.page("Choisir un mot de passe", formulaire("/nouveau-mot-de-passe", f'<input type="hidden" name="j" value="{e(p.get("j", ""))}">' + MDP, "Enregistrer"))
        if u.path == "/contact":
            return self.aller(VITRINE + "/contact/")
        c, _ = self.session()
        if u.path == "/messages" and c and c["admin"] and c["etat"] == "actif":
            return self.messages()
        if u.path in ("/", "/admin", "/messages"):
            if not c:
                return self.aller("/connexion")
            if u.path != "/" or c["admin"]:
                return self.admin(c) if c["admin"] else self.page("Page introuvable", "", 404)
            return self.page(f"Bonjour {c['nom']}", {"actif": "<p>Votre compte est accepté. Ouvrez Aidorix, puis connectez-vous avec cet e-mail et votre mot de passe.</p>",
                             "attente": "<p>Votre demande est en attente. Vous recevrez un e-mail dès qu'elle sera traitée.</p>"}.get(c["etat"], "<p>Ce compte n'est pas actif.</p>") + formulaire("/sortie", "", "Se déconnecter"))
        self.page("Page introuvable", '<p><a href="/connexion">Se connecter</a></p>', 404)

    def admin(self, moi):
        lignes = ""
        for c in q("SELECT * FROM comptes ORDER BY etat!='attente', cree DESC LIMIT 500"):
            b = {"attente": [("accepter", "Accepter", ""), ("refuser", "Refuser", "s")], "actif": [("bloquer", "Bloquer", "s")], "bloque": [("accepter", "Débloquer", "s")], "refuse": [("accepter", "Accepter", "s")]}.get(c["etat"], [])
            if c["id"] == moi["id"]:
                b = []
            lignes += (f"<tr><td><strong>{e(c['nom'])}</strong><br><small>{e(c['societe'])}</small></td><td>{e(c['courriel'])}</td><td>{time.strftime('%d/%m/%Y', time.gmtime(c['cree']))}</td><td>{ETATS[c['etat']]}</td><td>"
                       + "".join(f'<form method="post" action="/admin"><input type="hidden" name="id" value="{c["id"]}"><input type="hidden" name="action" value="{a}"><button class="{k}">{t}</button></form>' for a, t, k in b) + "</td></tr>")
        n = un("SELECT count(*) n FROM messages")["n"]
        self.page("Demandes et comptes", f'<p><a href="/messages">Messages reçus ({n})</a></p><div class="t"><table><thead><tr><th>Nom</th><th>E-mail</th><th>Demandé le</th><th>État</th><th>Action</th></tr></thead><tbody>{lignes}</tbody></table></div>' + formulaire("/sortie", "", "Se déconnecter"), large=True)

    def corps(self):
        try:
            n = int(self.headers.get("Content-Length", "0"))
        except ValueError:
            n = -1
        if not 0 <= n <= TAILLE_MAX or self.headers.get("Transfer-Encoding"):
            self.close_connection = True
            self.repondre(413, "", "text/plain", (("Connection", "close"),))
            return None
        try:
            return self.rfile.read(n).decode()
        except UnicodeDecodeError:
            self.repondre(400, "", "text/plain")
            return None

    def do_POST(self):
        brut = self.corps()
        if brut is None:
            return
        chemin = urlsplit(self.path).path
        if chemin.startswith("/api/"):
            try:
                d = json.loads(brut or "{}")
            except ValueError:
                d = None
            return self.api(chemin, d) if isinstance(d, dict) else self.js({"error": "Demande invalide"}, 400)
        origine = self.headers.get("Origin", "null")
        if chemin == "/contact":
            return self.contact(brut, origine)
        if origine != SITE and not (origine == "null" and self.headers.get("Sec-Fetch-Site") == "same-origin"):
            return self.page("Demande refusée", "<p>Rouvrez la page et recommencez.</p>", 403)
        f = {k: v[0].strip() if k != "mdp" else v[0] for k, v in parse_qs(brut).items()}
        action = {"/inscription": self.inscription, "/connexion": self.connexion, "/oubli": self.oubli, "/confirmer": self.confirmer,
                  "/nouveau-mot-de-passe": self.nouveau_mdp, "/admin": self.decision, "/messages": self.effacer_message, "/sortie": self.sortie}.get(chemin)
        return action(f) if action else self.page("Page introuvable", "", 404)

    def contact(self, brut, origine):
        """Formulaire de aidorix.com. Le message est garde ici, puis envoye aux administrateurs."""
        if origine != VITRINE:
            return self.page("Demande refusée", f'<p>Écrivez-nous depuis <a href="{VITRINE}/contact/">la page Contact</a>.</p>', 403)
        f = {k: v[0].strip() for k, v in parse_qs(brut).items()}
        direct = f.get("direct") == "1"
        ligne = lambda k, n: re.sub(r"[\x00-\x1f\x7f]+", " ", f.get(k, ""))[:n].strip()
        nom, courriel, sujet, ident = ligne("nom", 80), ligne("courriel", 150), f.get("sujet", ""), ligne("identifiant", 20)
        texte = re.sub(r"[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]", "", f.get("message", "").replace("\r\n", "\n"))
        code, err = 400, ("Écrivez votre nom." if len(nom) < 2 else "Vérifiez votre adresse e-mail." if not COURRIEL.fullmatch(courriel) else "Choisissez un sujet." if sujet not in SUJETS
                          else "Écrivez votre message (10 caractères ou plus)." if len(texte) < 10 else "Votre message est trop long (4 000 caractères au maximum)." if len(texte) > 4000 else "")
        piege = bool(f.get("site"))
        if not err and not piege:
            t = int(time.time())
            q("DELETE FROM messages WHERE cree<?", t - GARDE_MESSAGES)
            if trop("contact " + self.ip(), 3) or un("SELECT count(*) n FROM messages WHERE cree>?", t - JOUR)["n"] >= MESSAGES_PAR_JOUR:
                code, err = 429, "Trop de messages envoyés. Réessayez plus tard, ou écrivez-nous par e-mail."
        if not err and not piege:
            q("INSERT INTO messages(nom,courriel,sujet,identifiant,texte,cree) VALUES(?,?,?,?,?,?)", nom, courriel, sujet, ident, texte, t)
            for a in q("SELECT courriel FROM comptes WHERE admin=1 AND etat='actif'"):
                envoyer(a["courriel"], f"Contact Aidorix : {SUJETS[sujet]}", f"De : {nom} <{courriel}>\nSujet : {SUJETS[sujet]}\n" + (f"Identifiant Aidorix : {ident}\n" if ident else "")
                        + f"\n{texte}\n\n---\nPour répondre, utilisez simplement « Répondre ».\nTous les messages : {SITE}/messages", courriel)
        if direct:
            return self.js({"erreur": err} if err else {"ok": True}, code if err else 200, (("Access-Control-Allow-Origin", VITRINE), ("Vary", "Origin")))
        retour = f'<p><a href="{VITRINE}/contact/">Revenir à la page Contact</a></p>'
        self.page("Message non envoyé", retour, code, err) if err else self.page("Message envoyé", "<p>Merci. Nous vous répondrons à l'adresse que vous avez indiquée.</p>" + retour)

    def messages(self):
        blocs = "".join(f"""<article><h2>{e(SUJETS.get(m['sujet'], m['sujet']))}</h2><p><strong>{e(m['nom'])}</strong>, <a href="mailto:{e(m['courriel'])}">{e(m['courriel'])}</a><br><small>{time.strftime('%d/%m/%Y à %H:%M', time.gmtime(m['cree'] + 3600))}{', identifiant ' + e(m['identifiant']) if m['identifiant'] else ''}</small></p>
<p class="msg">{e(m['texte'])}</p><form method="post" action="/messages"><input type="hidden" name="id" value="{m['id']}"><button class="s">Supprimer</button></form></article>""" for m in q("SELECT * FROM messages ORDER BY cree DESC LIMIT 200"))
        self.page("Messages reçus", '<p><a href="/admin">Demandes et comptes</a></p>' + (blocs or "<p>Aucun message pour le moment.</p>"), large=True)

    def effacer_message(self, f):
        moi, _ = self.session()
        if not (moi and moi["admin"] and moi["etat"] == "actif"):
            return self.page("Page introuvable", "", 404)
        if f.get("id", "").isdigit() and len(f["id"]) < 12:
            q("DELETE FROM messages WHERE id=?", int(f["id"]))
        self.aller("/messages")

    def authentifier(self, courriel, mdp):
        """Rend (compte, erreur). Meme message et meme duree que le compte existe ou non."""
        courriel = str(courriel).strip().lower()[:150]
        mdp = str(mdp)
        if trop("ip " + self.ip(), 30) or trop("compte " + courriel):
            return None, "Trop d'essais. Attendez 15 minutes."
        c = un("SELECT * FROM comptes WHERE courriel=?", courriel)
        bon = len(mdp) <= 200 and bon_mdp(mdp, c["secret"] if c else FAUX)
        if not (c and bon):
            return None, "E-mail ou mot de passe incorrect."
        with verrou:
            compteurs.pop("compte " + courriel, None)
        return c, {"nouveau": "Confirmez d'abord votre adresse avec le lien reçu par e-mail.", "refuse": "Ce compte n'a pas été accepté.", "bloque": "Ce compte est bloqué."}.get(c["etat"])

    def inscription(self, f):
        nom, courriel, mdp = f.get("nom", ""), f.get("courriel", "").lower(), f.get("mdp", "")
        err = ("Écrivez votre nom." if not 2 <= len(nom) <= 80 or re.search(r"[\x00-\x1f<>]|https?:", nom) else "Vérifiez l'adresse e-mail." if len(courriel) > 150 or not COURRIEL.fullmatch(courriel)
               else "Choisissez un mot de passe de 12 caractères ou plus." if not 12 <= len(mdp) <= 200 else "Choisissez un mot de passe différent de votre e-mail." if courriel.split("@")[0] in mdp.lower() and len(mdp) < 20
               else "Trop de demandes. Réessayez dans 15 minutes." if trop("inscription " + self.ip(), 5) else "")
        if err:
            return self.page("Créer un compte", F_INSCRIPTION, 400, err)
        secret = hacher(mdp)
        c = un("SELECT * FROM comptes WHERE courriel=?", courriel)
        if not c:
            q("INSERT OR IGNORE INTO comptes(courriel,nom,societe,secret,cree) VALUES(?,?,?,?,?)", courriel, nom, re.sub(r"[\x00-\x1f]", "", f.get("societe", ""))[:80], secret, int(time.time()))
            c = un("SELECT * FROM comptes WHERE courriel=?", courriel)
            journal("inscription", c["id"])
            lien_confirmation(c)
        elif not trop("courriel " + courriel, 3):
            if c["etat"] == "nouveau":
                lien_confirmation(c)
            else:
                envoyer(courriel, "Vous avez déjà un compte Aidorix", f"Bonjour {c['nom']},\n\nQuelqu'un a demandé un compte avec votre adresse, mais vous en avez déjà un.\nMot de passe oublié : {SITE}/oubli")
        self.page("Regardez vos e-mails", "<p>Nous vous avons envoyé un lien pour confirmer votre adresse. Vérifiez aussi les spams.</p>")

    def confirmer(self, f):
        c = compte_du_jeton(f.get("j"), "confirmer")
        if not c:
            return self.page("Lien expiré", '<p>Ce lien ne marche plus. <a href="/inscription">Refaites la demande</a> pour en recevoir un autre.</p>', 400)
        q("DELETE FROM jetons WHERE compte=? AND usage='confirmer'", c["id"])
        if c["etat"] == "nouveau":
            q("UPDATE comptes SET etat='attente' WHERE id=? AND etat='nouveau'", c["id"])
            journal("confirmation", c["id"])
            for a in q("SELECT courriel FROM comptes WHERE admin=1 AND etat='actif'"):
                envoyer(a["courriel"], "Nouvelle demande de compte Aidorix", f"{c['nom']} ({c['courriel']}) demande un compte.\n\nAccepter ou refuser : {SITE}/admin")
        self.page("Adresse confirmée", "<p>Votre demande est envoyée. Vous recevrez un e-mail dès qu'elle sera acceptée.</p>")

    def connexion(self, f):
        c, err = self.authentifier(f.get("courriel", ""), f.get("mdp", ""))
        if err:
            return self.page("Se connecter", F_CONNEXION, 403, err)
        self.aller("/", (("Set-Cookie", f"__Host-session={creer_jeton(c['id'], 'web')}; Path=/; Secure; HttpOnly; SameSite=Strict; Max-Age={DUREE['web']}"),))

    def sortie(self, f):
        _, j = self.session()
        if j:
            q("DELETE FROM jetons WHERE empreinte=?", empreinte(j))
        self.aller("/connexion", (("Set-Cookie", "__Host-session=; Path=/; Secure; HttpOnly; SameSite=Strict; Max-Age=0"),))

    def oubli(self, f):
        courriel = f.get("courriel", "").lower()[:150]
        if not trop("oubli " + self.ip(), 5) and not trop("courriel " + courriel, 3):
            c = un("SELECT * FROM comptes WHERE courriel=? AND etat IN('attente','actif')", courriel)
            if c:
                envoyer(courriel, "Choisir un nouveau mot de passe", f"Bonjour {c['nom']},\n\nPour choisir un nouveau mot de passe, ouvrez ce lien dans l'heure :\n{SITE}/nouveau-mot-de-passe?j={creer_jeton(c['id'], 'reinitialiser')}\n\nSi vous n'avez rien demandé, ignorez ce message.")
        self.page("Regardez vos e-mails", "<p>Si un compte existe avec cette adresse, un lien vient d'être envoyé.</p>")

    def nouveau_mdp(self, f):
        c, mdp = compte_du_jeton(f.get("j"), "reinitialiser"), f.get("mdp", "")
        if not c or c["etat"] not in ("attente", "actif"):
            return self.page("Lien expiré", '<p>Ce lien ne marche plus. <a href="/oubli">Demandez-en un autre</a>.</p>', 400)
        if not 12 <= len(mdp) <= 200:
            return self.page("Choisir un mot de passe", formulaire("/nouveau-mot-de-passe", f'<input type="hidden" name="j" value="{e(f["j"])}">' + MDP, "Enregistrer"), 400, "Choisissez un mot de passe de 12 caractères ou plus.")
        q("UPDATE comptes SET secret=? WHERE id=?", hacher(mdp), c["id"])
        q("DELETE FROM jetons WHERE compte=?", c["id"])
        journal("mot de passe change", c["id"])
        self.page("Mot de passe enregistré", '<p>Tous vos appareils ont été déconnectés. <a href="/connexion">Se connecter</a></p>')

    def decision(self, f):
        moi, _ = self.session()
        if not (moi and moi["admin"] and moi["etat"] == "actif"):
            return self.page("Page introuvable", "", 404)
        c = un("SELECT * FROM comptes WHERE id=?", int(f["id"])) if f.get("id", "").isdigit() and len(f["id"]) < 10 else None
        regle = {"accepter": (("attente", "bloque", "refuse"), "actif"), "refuser": (("attente",), "refuse"), "bloquer": (("actif",), "bloque")}.get(f.get("action"))
        if c and regle and c["id"] != moi["id"] and c["etat"] in regle[0]:
            q("UPDATE comptes SET etat=? WHERE id=?", regle[1], c["id"])
            journal(f["action"], c["id"], moi["id"])
            if regle[1] != "actif":
                q("DELETE FROM jetons WHERE compte=?", c["id"])
            elif c["etat"] == "attente":
                envoyer(c["courriel"], "Votre compte Aidorix est accepté", f"Bonjour {c['nom']},\n\nVotre compte est accepté. Téléchargez Aidorix, puis connectez-vous avec cet e-mail et votre mot de passe :\nhttps://aidorix.com/telechargement/")
        self.aller("/admin")

    def api(self, chemin, d):
        if chemin == "/api/login":
            c, err = self.authentifier(d.get("username") or "", d.get("password") or "")
            if not err and c["etat"] != "actif":
                err = "Votre demande de compte est en attente d'accord."
            if err:
                return self.js({"error": err})
            journal("connexion application", c["id"])
            return self.js({"type": "access_token", "access_token": creer_jeton(c["id"], "app", str(d.get("id") or "")), "user": self.profil(c)})
        a = self.headers.get("Authorization", "")
        j = a[7:] if a.startswith("Bearer ") else ""
        c = compte_du_jeton(j, "app")
        if not c or c["etat"] != "actif":
            return self.js({"error": "Connectez-vous de nouveau."}, 401)
        if chemin == "/api/currentUser":
            return self.js(self.profil(c))
        if chemin == "/api/logout":
            q("DELETE FROM jetons WHERE empreinte=?", empreinte(j))
            return self.js({})
        self.js({"error": "Indisponible"}, 404)

    @staticmethod
    def profil(c):
        return {"name": c["courriel"], "display_name": c["nom"], "email": c["courriel"], "status": 1, "is_admin": False}


class Interne(BaseHTTPRequestHandler):
    """Repond au serveur de mise en relation : ce jeton a-t-il le droit de controler un ordinateur ?"""
    timeout = 5

    def log_message(self, *a):
        pass

    def do_GET(self):
        a = self.headers.get("Authorization", "")
        c = compte_du_jeton(a[7:], "app") if a.startswith("Bearer ") else None
        self.send_response(204 if c and c["etat"] == "actif" else 403)
        self.end_headers()


def principal():
    global db
    db = ouvrir()
    if sys.argv[1:2] == ["admin"]:
        n = q("UPDATE comptes SET admin=1, etat='actif' WHERE courriel=? AND etat IN('attente','actif') RETURNING id", sys.argv[2].lower())
        print("administrateur ajoute" if n else "ECHEC : inscrivez-vous et confirmez l'adresse d'abord")
        return 0 if n else 1
    i = Serveur(("127.0.0.1", PORT_INTERNE), Interne)
    threading.Thread(target=i.serve_forever, daemon=True).start()
    Serveur((ECOUTE, PORT), Page).serve_forever()


if __name__ == "__main__":
    sys.exit(principal())
