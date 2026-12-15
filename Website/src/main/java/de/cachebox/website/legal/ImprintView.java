package de.cachebox.website.legal;

import com.vaadin.flow.router.PageTitle;
import com.vaadin.flow.router.Route;
import com.vaadin.flow.server.auth.AnonymousAllowed;
import de.cachebox.website.MainLayout;

@AnonymousAllowed
@Route(value = "impressum", layout = MainLayout.class)
@PageTitle("Impressum – iCachebox")
public class ImprintView extends LegalPage {
    public ImprintView(LegalDetails details) {
        super("/legal/impressum.md", details);
    }
}
