package de.cachebox.website.legal;

import com.vaadin.flow.component.html.Div;
import com.vaadin.flow.component.html.Paragraph;
import com.vaadin.flow.component.markdown.Markdown;

import java.io.IOException;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;

/** Basis der Rechtsseiten: Markdown aus {@code resources/legal}, Anbieterangaben aus {@link LegalDetails} eingesetzt. */
abstract class LegalPage extends Div {

    LegalPage(String resource, LegalDetails details) {
        this(resource, details, false);
    }

    LegalPage(String resource, LegalDetails details, boolean english) {
        addClassNames("page", "manual");
        String text = load(resource);
        if (text == null) {
            add(new Paragraph(english ? "The text could not be loaded." : "Der Text konnte nicht geladen werden."));
            return;
        }
        if (!details.complete()) {
            Paragraph notice = new Paragraph(english
                    ? "The provider details have not been set on this server yet."
                    : "Die Anbieterangaben sind auf diesem Server noch nicht hinterlegt.");
            notice.getStyle().set("color", "var(--lumo-error-text-color, #b00020)");
            add(notice);
        }
        Markdown markdown = new Markdown(details.fill(text, english));
        markdown.addClassName("manual-text");
        add(markdown);
    }

    private static String load(String resource) {
        try (InputStream in = LegalPage.class.getResourceAsStream(resource)) {
            return in == null ? null : new String(in.readAllBytes(), StandardCharsets.UTF_8);
        } catch (IOException ex) {
            return null;
        }
    }
}
