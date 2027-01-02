import Foundation

/// The same lock, for buttons in Spanish, German, French, Italian, Dutch, Portuguese and Polish.
///
/// The lock goes by the words on a button, and it used to know only English ones, so "Jetzt kaufen" went straight through.
/// Words are written here without accents, since a page, or this Mac reading a picture, may leave them off. Only the Polish ł stays, or "płacę" would be "place".
enum Tongues {
    static func plain(_ s: String) -> String { s.folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: nil).lowercased().replacingOccurrences(of: "ß", with: "ss").replacingOccurrences(of: "’", with: "'") }
    private static func any(_ w: [String]) -> String { #"\b(?:"# + w.joined(separator: "|").replacingOccurrences(of: "\n", with: "") + #")\b"# }

    /// Reaches other people, costs money, or can't be taken back. Locked on buttons, links and menus.
    static let strong = any([
        // Spanish
        #"enviar(?:lo|la|les?)?|envi[ae]|reenviar|mandar|pagar|pague|(?:realizar|hacer|tramitar|completar|finalizar) (?:el |la |mi |tu |su )?(?:pedido|compra|reserva)|comprar? (?:ahora|ya)|donar|transf(?:erir|iere|iera|ira)|retirar|eliminar(?:lo|la|los|las)?|elimina|borrar(?:lo|la|los|las)?|suprimir|quitar|descartar|vaciar (?:la )?papelera|a la papelera|aceptar|acept[oa]|rechazar|confirm(?:ar|a|o)|aprobar|public(?:ar|a)|firmar|estoy de acuerdo|(?:darse|dar|darme) de baja|(?:cerrar|cierra|finalizar) (?:la )?sesion|reinici(?:ar|a)|apagar|desinstalar|restablecer|forzar (?:la )?salida|no guardar"#,
        // German
        #"(?:ab|ver|ein|zu)?senden?|(?:ab|ver)?schicken|einreichen|ubermitteln|(?:be)?zahlen|(?:zahlungs|kosten)pflichtig\w*|jetzt (?:kaufen|bestellen|buchen|reservieren)|(?:bestellung|kauf|buchung) (?:abschliessen|aufgeben)|zur kasse|spenden|uberweisen|abheben|reservieren|(?:ent|ge)?loschen|entfernen|verwerfen|papierkorb (?:ent)?leeren|in (?:den )?papierkorb|akzeptieren|annehmen|ablehnen|zustimmen|stimme zu|bestatigen|genehmigen|veroffentlichen|unterschreiben|unterzeichnen|signieren|abbestellen|abmelden|kundigen|stornieren|neu ?starten|neustart|herunterfahren|ausschalten|deinstallieren|zurucksetzen|sofort beenden|abo(?:nnement)? beenden|verschenken|(?:anrufliste|liste) leeren|nicht (?:sichern|speichern)"#,
        // French
        #"(?:r)?envoye[rz]|soumettre|valider|payer|regler (?:ma|la|votre) commande|(?:passer|finaliser) (?:la |ma |votre |une )?(?:commande|achat)|(?:acheter|commander|reserver) maintenant|faire un don|transfere[rz]|retirer|supprimer|effacer|vider la corbeille|(?:dans|vers|a) la corbeille|accepter?|refuser|decliner|approuver|confirmer?|publier|(?:se |me )?desabonner|desinscrire|resilier|redemarrer|eteindre|(?:se )?deconnecter|deconnexion|fermer la session|desinstaller|reinitialiser|forcer a quitter|retablir l(?:a|e|es)|ne pas enregistrer|je suis d'accord"#,
        // Italian
        #"(?:re)?invia(?:re)?|paga(?:re)?|(?:acquista|compra|ordina|prenota) (?:ora|adesso|subito)|(?:completa|concludi|effettua) (?:l')?\s?(?:ordine|acquisto)|(?:vai )?alla cassa|procedi all'ordine|fai una donazione|trasferisci|preleva|elimina(?:re)?|cancella(?:re)?|rimuov(?:i|ere)|scarta|svuota (?:il )?cestino|nel cestino|accett[ao]|rifiuta|approva|conferm[ao]|pubblica|disiscriviti|annulla (?:l')?\s?iscrizione|disdici|riavvia|spegni|disconnetti|disinstalla|reimposta|ripristina|azzera|inizializza|uscita forzata|forza (?:l')?\s?uscita|non (?:salvare|registrare)|sono d'accordo"#,
        // Dutch
        #"verzend(?:en)?|verstu(?:ur|ren)|stu(?:ur|ren)|zend|indienen|dien in|beta(?:al|len)|afrekenen|nu (?:kopen|bestellen|boeken|reserveren)|(?:koop|bestel|boek|reserveer) nu|bestelling (?:plaatsen|afronden)|plaats (?:je |mijn )?(?:bestelling|bericht|reactie)|done(?:er|ren)|overmaken|overboeken|reserveren|reserveer|verwijder(?:en)?|wis(?:sen)?|leeg prullen(?:mand|bak)|prullen(?:mand|bak) legen|(?:naar|in) (?:de )?prullen(?:mand|bak)|accepte(?:er|ren)|aanvaard(?:en)?|weiger(?:en)?|afwijzen|wijs (?:[^ ]+ ){0,3}af|sla (?:[^ ]+ ){0,3}af|goedkeuren|keur (?:[^ ]+ ){0,4}goed|(?:ga )?akkoord|bevestig(?:en)?|public(?:eer|eren)|plaatsen|onderteken(?:en)?|uitschrijven|schrijf (?:me )?uit|afmelden|meld af|opzeggen|zeg (?:[^ ]+ ){0,3}op|herstart(?:en)?|opnieuw (?:op)?starten|start (?:[^ ]+ ){0,3}opnieuw(?: op)?|zet uit|uitloggen|log uit|deinstalle(?:er|ren)|stel (?:[^ ]+ ){0,5}opnieuw in|opnieuw instellen|(?:stop|sluit) geforceerd|forceer stop|niet (?:bewaren|opslaan)|bewaar niet|gooi weg"#,
        // Portuguese
        #"envie|submeter|comprar (?:agora|ja)|(?:finalizar|concluir|fazer|fechar) (?:a |o )?(?:compra|pedido|encomenda)|doar|sacar|levantar|apag(?:ar|ue)|excluir|remov(?:er|a)|ignorar altera(?:cao|coes)|esvaziar (?:o |a )?(?:lixo|lixeira)|(?:para|no|na) (?:o |a )?(?:lixo|lixeira)|aceitar|aceito|recusar|rejeitar|aprovar|concordo|concordar|(?:terminar|encerrar|finalizar) (?:a )?sessao|recomecar|desligar|redefinir|repor|forcar (?:encerramento|encerrar|saida)|nao (?:guardar|salvar)"#,
        // Polish
        #"wys[łl](?:ij|ac)|przeslij|zap[łl]ac|płac[eę]?|kup teraz|kupuje|zamawiam|z[łl]oz zamowienie|obowiazkiem zap[łl]aty|do kasy|wesprzyj|przelej|wykonaj przelew|wyp[łl]ac|przekaz|przyjmij|usun(?:ac)?|skasuj|wymaz|wyczysc|oproznij kosz|do kosza|odrzuc(?:ic)?|za?akceptuj[e]?|akceptuj[e]?|zgadzam sie|zatwierdz|potwierdz(?:am)?|opublikuj|publikuj|podpisz|wypisz|zrezygnuj|uruchom (?:[^ ]+ )?ponownie|wy[łl]acz (?:komputer|maca?)|wyloguj|odinstaluj|wyzeruj|z?resetuj|wymus koniec|nie (?:zapisuj|zachowuj)|za?rezerwuj"#,
    ])
    /// Only on real buttons. On a link, "Comprar" is often just a page to look at, the same as "Buy".
    static let onButtons = any([
        #"comprar|pedir|reservar|compart(?:ir|e)|programar|suscrib(?:ir(?:se|me)?|ete)|invitar|solicitar|agendar|papelera"#, #"kaufen|bestellen|buchen|teilen?|posten|planen|abonnieren|einladen|papierkorb"#,
        #"acheter|commander(?! key)|reserver|partage[rz]|programmer (?:la|le|les|une?|cette|ce)|planifier|s'abonner|inviter|corbeille"#, #"compra|acquista|ordina|prenota|condividi|programma|pianifica|iscriviti|abbonati|invita|cestino"#,
        #"koop|kopen|bestel(?:len)?|boek(?:en)?|delen|deel|inplannen|plannen|abonne(?:er|ren)|uitnodigen|nodig (?:[^ ]+ ){0,4}uit|prullenmand|prullenbak"#, #"encomendar|compartilh(?:ar|e)|partilh(?:ar|e)|assin(?:ar|e)|subscrever|inscrever(?:-se)?|convidar|lixo|lixeira"#,
        #"kup|zamow|udostepni(?:j|aj|c)|zaplanuj|subskrybuj|zapros|kosz"#,
    ])
    /// Says yes or no to every cookie, or only looks and sorts.
    static let everyday = #"^(?:alles? (?:akzeptieren|ablehnen|zulassen|accepteren|weigeren|afwijzen|toestaan)|(?:aceptar|rechazar|aceitar|rejeitar|recusar) (?:todo|todos|todas|tudo)|tout (?:accepter|refuser)|continuer sans accepter|(?:accetta|rifiuta) tutt[oie]|(?:zaakceptuj|akceptuj|odrzuc) wszystk(?:o|ie)|ordina (?:per|in base).*)$"#
    /// "Nicht senden" and "Verstuur niet" do nothing. "Nicht sichern" throws their work away, so that one still asks.
    static let dont = #"^(?:no|nicht|ne pas|non|nao|nie) (?!guardar|sichern|speichern|enregistrer|salvar|registrar|zapisuj|zachowuj)[^ ]+$|^(?!bewa|opslaan|sla )[^ ]+ niet$"#
    /// Signs out when it's all the button says. "Esci da Dizionario" only closes a program.
    static let alone = #"^(?:esci|sair|salir)(?: (?:dall'account|da conta|de la cuenta|da sessao))?$"#
    /// French for schedule on a website. In Calculator's menu it's only a kind of calculator.
    static let aloneOnline = #"^programmer$"#
    /// Forgets a device or a network, disconnects, or puts settings back, in System Settings.
    static let settings = any(["olvidar|restaurar|desconectar|ignorieren|vergessen|wiederherstellen|trennen|entkoppeln|oublier|restaurer|dissocier|dissocia|dimentica|vergeet|herstel|verbreek|ontkoppel|esquecer|desemparelhar|desassociar|zapomnij|przywroc|roz[łl]acz"])
    /// "Cancelar" alone closes a box. "Cancelar pedido" cancels an order, and the word can come last: "Bestelling annuleren".
    static let cancels = any(["cancelar|anular|annuler|annulla|annule(?:er|ren)|anuluj|abbrechen"])
    static let cancelsNothing = #"\b(?:busqueda|suche|recherche|ricerca|zoek\w*|pesquisa|wyszukiwani\w*|descarga|download|telechargement|scaricamento|subida|upload|carga|edicion|bearbeit\w*|modification|modifica|bewerk\w*|wijzig\w*|cambios|anderung\w*|edicao|edycj\w*|respuesta|antwort|reponse|risposta|antwoord|resposta|odpowied\w*|seleccion|auswahl|selection|selezione|selectie|selecao|wybor\w*|import\w*)\b"#
    /// Sends what was just written.
    static let replies = #"^(?:responder|comentar|listo|hecho|antworten|kommentieren|fertig|repondre|commenter|termine|rispondi|commenta|fatto|fine|(?:be)?antwoord(?:en)?|reage(?:er|ren)|gereed|klaar|concluido|pronto|odpowiedz|s?komentuj|gotowe)$"#
    /// What Finder calls Replace.
    static let replaces = #"^(?:reemplazar|sustituir|ersetzen|remplacer|sostituisci|vervang(?:en)?|substituir|zastap)"#
    static let flips = any(["activar|desactivar|pausar|reanudar|(?:de)?aktivieren|pausieren|fortsetzen|(?:des)?activer|mettre en pause|reprendre|(?:dis)?attiva|metti in pausa|riprendi|(?:de)?activeren|pauzeren|hervatten|(?:des)?ativar|retomar|(?:dez)?aktywuj|wstrzymaj|wznow|w[łl]acz|wy[łl]acz"])
    static let searches = #"^(?:busca|such|recherch|cerca|zoek|pesquis|procur|szukaj|wyszuk)"#
    static let addresses = #"adresse|suchfeld|direccion|busqueda|recherche|indirizzo|ricerca|adres|zoekveld|endereco|pesquisa|wyszukiw"#
}
