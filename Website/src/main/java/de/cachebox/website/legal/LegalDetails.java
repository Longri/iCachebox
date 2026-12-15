package de.cachebox.website.legal;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;

import java.util.stream.Collectors;
import java.util.stream.Stream;

/**
 * Die Anbieterangaben für Impressum und Datenschutzerklärung. Sie stehen <b>nicht</b> im Quelltext (das Repository ist
 * öffentlich), sondern in der {@code .env} neben der Jar: {@code LEGAL_NAME}, {@code LEGAL_STREET}, {@code LEGAL_CITY},
 * {@code LEGAL_EMAIL}, optional {@code LEGAL_PHONE}. Fehlt etwas Pflichtiges, weist die Seite darauf hin, statt leere
 * Felder zu zeigen.
 */
@Component
public class LegalDetails {

    private final String name, street, city, email, phone;

    public LegalDetails(@Value("${website.legal.name:}") String name,
                        @Value("${website.legal.street:}") String street,
                        @Value("${website.legal.city:}") String city,
                        @Value("${website.legal.email:}") String email,
                        @Value("${website.legal.phone:}") String phone) {
        this.name = name.strip();
        this.street = street.strip();
        this.city = city.strip();
        this.email = email.strip();
        this.phone = phone.strip();
    }

    /** Name, Anschrift und E-Mail sind für ein Impressum Pflicht (§ 5 DDG). */
    public boolean complete() {
        return !name.isEmpty() && !street.isEmpty() && !city.isEmpty() && !email.isEmpty();
    }

    /** Setzt {@code {{name}}}, {@code {{anschrift}}}, {@code {{email}}} und {@code {{telefon}}} in einen Markdown-Text ein. */
    public String fill(String markdown) {
        return fill(markdown, false);
    }

    /** Wie {@link #fill(String)}, auf Wunsch mit englischen Beschriftungen. */
    public String fill(String markdown, boolean english) {
        String address = Stream.of(name, street, city).filter(s -> !s.isEmpty())
                .collect(Collectors.joining("  \n"));
        String missing = english ? "_(not provided yet)_" : "_(noch nicht hinterlegt)_";
        return markdown
                .replace("{{anschrift}}", address.isEmpty() ? missing : address)
                .replace("{{name}}", name.isEmpty() ? missing : name)
                .replace("{{email}}", email.isEmpty() ? missing : email)
                .replace("{{telefon}}", phone.isEmpty() ? "" : (english ? "Phone: " : "Telefon: ") + phone);
    }
}
