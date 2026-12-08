# Dashboard zelf live zetten (Mac)

Met één commando versleutel je het dashboard, zet je het op GitHub (main en site)
en wacht je tot https://maties-sport-security.github.io/Maties-Dashboard/ de nieuwe versie toont.

Alleen de **versleutelde** `index.html` gaat ooit naar GitHub. De onversleutelde
bron (`dashboard-bron.html`) blijft op je Mac (staat in `.gitignore`), en het
wachtwoord staat alleen in de macOS-sleutelhanger (Keychain).

## 1. Eenmalig installeren

Open **Terminal** (Cmd+Spatie, typ "Terminal") en plak deze regels één voor één.

1. Homebrew (installatieprogramma voor Mac-tools). Volg wat het op het scherm zegt,
   ook de twee regels die het aan het eind laat zien ("Next steps"):

   ```
   /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
   ```

2. Node (voor StatiCrypt), git en de GitHub-tool:

   ```
   brew install node git gh
   ```

3. Inloggen bij GitHub (kies: GitHub.com, HTTPS, "Login with a web browser"):

   ```
   gh auth login
   gh auth setup-git
   ```

4. De repo op je Mac zetten (komt in je thuismap, map `Maties-Dashboard`):

   ```
   cd ~ && git clone https://github.com/maties-sport-security/Maties-Dashboard.git
   ```

5. Handig: een kort commando `maties` maken:

   ```
   echo "alias maties='~/Maties-Dashboard/publiceer.sh'" >> ~/.zshrc && source ~/.zshrc
   ```

6. Geef Claude toegang tot de map `Maties-Dashboard` als daarom gevraagd wordt.
   Claude zet daar dan na elke wijziging de nieuwe `dashboard-bron.html` neer.

StatiCrypt hoef je niet apart te installeren: het script haalt de juiste versie
(3.5.4) zelf op via `npx`.

## 2. Publiceren (elke keer)

Als Claude zegt dat de nieuwe versie klaarstaat:

```
maties "korte omschrijving"
```

(zonder alias: `cd ~/Maties-Dashboard && ./publiceer.sh "korte omschrijving"`)

De **eerste keer** vraagt het script het wachtwoord van het dashboard. Het
controleert of dat wachtwoord de huidige site opent (een typfout kan zo nooit
iedereen buitensluiten) en bewaart het daarna in de sleutelhanger. Daarna vraagt
het niets meer.

Het script loopt 6 stappen door en eindigt met:

- **groen "OK: de nieuwe versie staat live"**: klaar, ververs je browser.
- **"Geen wijzigingen"**: wat er live staat is al de nieuwste versie.
- **rood "STOP: ..."**: er is niets gepubliceerd; de regel zegt waarom.
  Plak de rode tekst in de chat bij Claude.

## Handig om te weten

- Wachtwoord veranderd of verkeerd opgeslagen: `./publiceer.sh --nieuw-wachtwoord`,
  daarna gewoon opnieuw publiceren.
- Het script gebruikt dezelfde "salt" als nu, dus wie "Remember me for 30 days"
  heeft aangevinkt hoeft niet opnieuw in te loggen.
- Het script stopt als er losse wijzigingen in de map staan, als de bron al
  versleuteld is, of als de bron niet compleet lijkt.
