package de.cachebox.website.legal;

import com.vaadin.flow.router.PageTitle;
import com.vaadin.flow.router.Route;
import com.vaadin.flow.server.auth.AnonymousAllowed;
import de.cachebox.website.MainLayout;

/** Datenschutzerklärung für App und Website; die Adresse gehört in die App-Store-Angaben. */
@AnonymousAllowed
@Route(value = "datenschutz", layout = MainLayout.class)
@PageTitle("Datenschutz – iCachebox")
public class PrivacyView extends LegalPage {
    public PrivacyView(LegalDetails details) {
        super("/legal/datenschutz.md", details);
    }
}
