package de.cachebox.website.legal;

import org.junit.jupiter.api.Test;

import java.io.IOException;
import java.nio.charset.StandardCharsets;

import static org.assertj.core.api.Assertions.assertThat;

class LegalDetailsTest {

    @Test
    void fillsAddressEmailAndPhone() {
        var details = new LegalDetails("Erika Muster", "Musterweg 1", "12345 Musterstadt", "mail@example.org", "");
        String text = details.fill("{{anschrift}}\n\nE-Mail: {{email}}\n\n{{telefon}}|{{name}}");
        assertThat(details.complete()).isTrue();
        assertThat(text).contains("Erika Muster  \nMusterweg 1  \n12345 Musterstadt")
                .contains("E-Mail: mail@example.org").endsWith("|Erika Muster").doesNotContain("{{");
    }

    @Test
    void phoneAppearsOnlyWhenGiven() {
        var details = new LegalDetails("A", "B", "C", "d@e.f", "0123");
        assertThat(details.fill("{{telefon}}")).isEqualTo("Telefon: 0123");
    }

    @Test
    void missingDetailsAreMarkedAndIncomplete() {
        var details = new LegalDetails("", "", "", "", "");
        assertThat(details.complete()).isFalse();
        assertThat(details.fill("{{anschrift}} {{email}}")).contains("noch nicht hinterlegt").doesNotContain("{{");
    }

    @Test
    void textsReferenceOnlyKnownPlaceholders() throws IOException {
        for (String file : new String[]{"/legal/datenschutz.md", "/legal/impressum.md", "/legal/privacy-en.md"}) {
            try (var in = LegalDetailsTest.class.getResourceAsStream(file)) {
                assertThat(in).as(file).isNotNull();
                String text = new String(in.readAllBytes(), StandardCharsets.UTF_8);
                var details = new LegalDetails("n", "s", "c", "e@x.y", "p");
                assertThat(details.fill(text)).as(file).doesNotContain("{{");
            }
        }
    }
}
