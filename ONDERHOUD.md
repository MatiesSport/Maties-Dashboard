# Onderhoud en noodgevallen – Maties Sport Security Dashboard

Live site: https://maties-sport-security.github.io/Maties-Dashboard/
Code: deze repository (`index.html` is het hele dashboard; GitHub Pages toont branch `site`, houd `main` en `site` gelijk).
Gegevens en accounts: Supabase, organisatie "Maties Sport Security", project `maties-dashboard` (gratis abonnement).
Database-opbouw: `supabase/schema.sql` (alleen nodig om een nieuw, leeg project op te zetten).

Dit is een aparte kopie van het SFC-dashboard. Het heeft eigen accounts en een eigen database; niets hiervan is gekoppeld aan SFC.

## Wat vanzelf gebeurt
- **Keep site online** (`.github/workflows/keepalive.yml`) draait om de 2 dagen:
  doet een echte databasevraag zodat Supabase niet in slaap valt, controleert de live site en de 3D-bibliotheek,
  en houdt zichzelf aan (schrijft af en toe een hartslag naar branch `keepalive`; die branch niet weggooien).
  Handmatig starten: tab **Actions** → *Keep site online* → **Run workflow**.
- Elke wijziging in de gedeelde versie komt ook in de tabel `ms_history` (oude versies terug te halen).

## Zonder internet
- `sw.js` bewaart de pagina en de 3D-bibliotheek op het toestel; zonder internet opent de bewaarde kopie.
- Installeren: op iPhone Safari → Deel → *Zet op beginscherm*; op Android Chrome → menu → *App installeren*.

## Het dashboard laadt niet / pill zegt "Offline"
1. Open https://supabase.com/dashboard → project `maties-dashboard`. Staat er **Paused**: druk op **Restore**. Gegevens blijven bewaard.
2. Kijk op https://status.supabase.com en https://www.githubstatus.com of er een storing is.

## Wachtwoord kwijt
- Een admin kan van elk ander account het wachtwoord wijzigen: menu → *Accounts & access*.
- Alle admin-wachtwoorden kwijt: in Supabase → **SQL Editor**:

```sql
select email, label, role, active from public.ms_profiles order by role, label;
update auth.users
   set encrypted_password = extensions.crypt('NIEUW-WACHTWOORD-HIER', extensions.gen_salt('bf')), updated_at = now()
 where email = 'accountnaam@maties-dashboard.local';
```

## Back-up
- Supabase gratis maakt geen back-ups die je kunt downloaden. Laat een admin **elke maand** op **Export** drukken en het JSON-bestand bewaren.

## Om in de gaten te houden
- Mails van Supabase en GitHub gaan naar de eigenaren (Maties-Gmail en Jurre). Lees ze: daar staan aankondigingen van limieten in.
- Gratis limieten Supabase: 500 MB database, 5 GB dataverkeer per maand.
