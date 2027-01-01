/// Local, account-bound read model for landscape administrators.
module neko.platform.presentation.web.workspace;

import std.ascii : toLower;
import std.algorithm : splitter;
import vibe.http.server : HTTPServerRequest, HTTPServerResponse;
import vibe.web.auth;
import vibe.web.web : noRoute, path, render;
import neko.platform.ports.usecases : IManageLandscapeUseCase;
import neko.platform.presentation.web.guard;

@safe:

struct WorkspaceText {
  string code, name, title, account, tenant, spaces, region, refresh, logout;
}

immutable WorkspaceText[] workspaceLanguages = [
  WorkspaceText("en", "English", "Local workspace", "Subaccount", "Tenant", "Spaces", "Active region", "Refresh", "Sign out"),
  WorkspaceText("fr", "Français", "Espace de travail local", "Sous-compte", "Locataire", "Espaces", "Région active", "Actualiser", "Déconnexion"),
  WorkspaceText("de", "Deutsch", "Lokaler Arbeitsbereich", "Unterkonto", "Mandant", "Bereiche", "Aktive Region", "Aktualisieren", "Abmelden"),
  WorkspaceText("ja", "日本語", "ローカルワークスペース", "サブアカウント", "テナント", "スペース", "アクティブなリージョン", "更新", "ログアウト"),
  WorkspaceText("sq", "Shqip", "Hapësira lokale e punës", "Nënllogaria", "Qiramarrësi", "Hapësirat", "Rajoni aktiv", "Rifresko", "Dil"),
  WorkspaceText("bg", "Български", "Локално работно пространство", "Подсметка", "Наемател", "Пространства", "Активен регион", "Обновяване", "Изход"),
  WorkspaceText("hr", "Hrvatski", "Lokalni radni prostor", "Podračun", "Zakupac", "Prostori", "Aktivna regija", "Osvježi", "Odjava"),
  WorkspaceText("cs", "Čeština", "Místní pracovní prostor", "Podúčet", "Nájemce", "Prostory", "Aktivní oblast", "Obnovit", "Odhlásit"),
  WorkspaceText("da", "Dansk", "Lokalt arbejdsområde", "Underkonto", "Lejer", "Områder", "Aktiv region", "Opdater", "Log ud"),
  WorkspaceText("nl", "Nederlands", "Lokale werkruimte", "Subaccount", "Tenant", "Ruimten", "Actieve regio", "Vernieuwen", "Afmelden"),
  WorkspaceText("et", "Eesti", "Kohalik tööruum", "Alamkonto", "Rentnik", "Ruumid", "Aktiivne piirkond", "Värskenda", "Logi välja"),
  WorkspaceText("fi", "Suomi", "Paikallinen työtila", "Alatili", "Vuokraaja", "Tilat", "Aktiivinen alue", "Päivitä", "Kirjaudu ulos"),
  WorkspaceText("el", "Ελληνικά", "Τοπικός χώρος εργασίας", "Υπολογαριασμός", "Μισθωτής", "Χώροι", "Ενεργή περιοχή", "Ανανέωση", "Αποσύνδεση"),
  WorkspaceText("hu", "Magyar", "Helyi munkaterület", "Alfiók", "Bérlő", "Területek", "Aktív régió", "Frissítés", "Kijelentkezés"),
  WorkspaceText("is", "Íslenska", "Staðbundið vinnusvæði", "Undirreikningur", "Leigjandi", "Svæði", "Virkt svæði", "Endurhlaða", "Skrá út"),
  WorkspaceText("it", "Italiano", "Area di lavoro locale", "Sottoaccount", "Tenant", "Spazi", "Regione attiva", "Aggiorna", "Esci"),
  WorkspaceText("lv", "Latviešu", "Lokālā darbvieta", "Apakškonts", "Nomnieks", "Telpas", "Aktīvais reģions", "Atjaunināt", "Izrakstīties"),
  WorkspaceText("lt", "Lietuvių", "Vietinė darbo sritis", "Paskyros dalis", "Nuomininkas", "Erdvės", "Aktyvus regionas", "Atnaujinti", "Atsijungti"),
  WorkspaceText("lb", "Lëtzebuergesch", "Lokalen Aarbechtsberäich", "Ënnerkonto", "Mandant", "Beräicher", "Aktiv Regioun", "Aktualiséieren", "Ofmellen"),
  WorkspaceText("cnr", "Crnogorski", "Lokalni radni prostor", "Podračun", "Zakupac", "Prostori", "Aktivna regija", "Osvježi", "Odjava"),
  WorkspaceText("mk", "Македонски", "Локален работен простор", "Потсметка", "Закупец", "Простори", "Активен регион", "Освежи", "Одјави се"),
  WorkspaceText("nb", "Norsk bokmål", "Lokalt arbeidsområde", "Underkonto", "Leietaker", "Områder", "Aktiv region", "Oppdater", "Logg ut"),
  WorkspaceText("nn", "Norsk nynorsk", "Lokalt arbeidsområde", "Underkonto", "Leigetakar", "Område", "Aktiv region", "Oppdater", "Logg ut"),
  WorkspaceText("pl", "Polski", "Lokalny obszar roboczy", "Subkonto", "Dzierżawca", "Przestrzenie", "Aktywny region", "Odśwież", "Wyloguj"),
  WorkspaceText("pt", "Português", "Área de trabalho local", "Subconta", "Inquilino", "Espaços", "Região ativa", "Atualizar", "Terminar sessão"),
  WorkspaceText("ro", "Română", "Spațiu de lucru local", "Subcont", "Locatar", "Spații", "Regiune activă", "Reîmprospătează", "Deconectare"),
  WorkspaceText("sk", "Slovenčina", "Miestny pracovný priestor", "Podúčet", "Nájomca", "Priestory", "Aktívny región", "Obnoviť", "Odhlásiť"),
  WorkspaceText("sl", "Slovenščina", "Lokalni delovni prostor", "Podračun", "Najemnik", "Prostori", "Aktivna regija", "Osveži", "Odjava"),
  WorkspaceText("es", "Español", "Espacio de trabajo local", "Subcuenta", "Inquilino", "Espacios", "Región activa", "Actualizar", "Cerrar sesión"),
  WorkspaceText("sv", "Svenska", "Lokal arbetsyta", "Underkonto", "Klientorganisation", "Utrymmen", "Aktiv region", "Uppdatera", "Logga ut"),
  WorkspaceText("tr", "Türkçe", "Yerel çalışma alanı", "Alt hesap", "Kiracı", "Alanlar", "Etkin bölge", "Yenile", "Çıkış"),
  WorkspaceText("sr", "Српски", "Локални радни простор", "Подналог", "Закупац", "Простори", "Активна регија", "Освежи", "Одјава"),
  WorkspaceText("bs", "Bosanski", "Lokalni radni prostor", "Podračun", "Zakupac", "Prostori", "Aktivna regija", "Osvježi", "Odjava"),
];

WorkspaceText workspaceText(string language) pure {
  foreach (part; language.splitter('-')) {
    auto code = toLower(part);
    if (code == "no") code = "nb";
    foreach (item; workspaceLanguages)
      if (item.code == code) return item;
    break;
  }
  return workspaceLanguages[0];
}

struct WorkspaceRow {
  string account, tenant, region;
  string[] spaces;
}

@requiresAuth
class WorkspaceWeb {
  private WebGuard guard;
  private IManageLandscapeUseCase landscape;
  mixin PageAuthentication;

  this(WebGuard guard, IManageLandscapeUseCase landscape) {
    this.guard = guard;
    this.landscape = landscape;
  }

  @auth(Role.landscapeRead) @path("/landscape/workspace")
  void getWorkspace(PageContext page, HTTPServerResponse res, string lang = "en",
      string account = "", string tenant = "") {
    auto labels = workspaceText(lang);
    WorkspaceRow[] rows;
    auto view = landscape.overview("");
    foreach (item; view.tree) {
      if (item.kind != "subaccount" || (account.length && item.key != account))
        continue;
      if (!page.isLandscapeManage && !landscape.mayAdminister(item.key, page.user.userName))
        continue;
      auto node = landscape.node(item.node);
      foreach (t; node.tenants) {
        if (tenant.length && (account.length == 0 || tenant != t.key))
          continue;
        auto row = WorkspaceRow(node.key, t.key, node.activeRegion);
        foreach (sp; t.spaces) row.spaces ~= sp.key;
        rows ~= row;
      }
    }
    // Never silently substitute the default tenant. Hide existence across scopes.
    if (!rows.length && (account.length || tenant.length)) {
      res.writeBody("404", 404, "text/plain");
      return;
    }
    res.headers["Content-Language"] = labels.code;
    render!("workspace.dt", page, labels, rows, account, tenant);
  }
}

unittest {
  assert(workspaceText("JA-JP").title == "ローカルワークスペース");
  assert(workspaceText("no").code == "nb");
  assert(workspaceText("unknown").code == "en");
  foreach (i, a; workspaceLanguages) {
    foreach (b; workspaceLanguages[0 .. i]) assert(a.code != b.code);
    foreach (field; a.tupleof) assert(field.length);
  }
}
