package de.cachebox.website.legal;

import com.vaadin.flow.router.PageTitle;
import com.vaadin.flow.router.Route;
import com.vaadin.flow.server.auth.AnonymousAllowed;
import de.cachebox.website.MainLayout;

/** English version of the privacy policy, for the English App Store listing. The German text is authoritative. */
@AnonymousAllowed
@Route(value = "privacy", layout = MainLayout.class)
@PageTitle("Privacy Policy – iCachebox")
public class PrivacyEnglishView extends LegalPage {
    public PrivacyEnglishView(LegalDetails details) {
        super("/legal/privacy-en.md", details, true);
    }
}
