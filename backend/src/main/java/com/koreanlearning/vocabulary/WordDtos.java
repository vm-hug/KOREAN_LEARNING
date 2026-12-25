package com.koreanlearning.vocabulary;

import com.koreanlearning.common.Publication;
import com.koreanlearning.user.UserAccount.Level;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import java.util.List;
import java.util.UUID;

final class WordDtos {

    enum PartOfSpeech {
        NOUN, VERB, ADJECTIVE, ADVERB, PARTICLE, PRONOUN, NUMERAL, PHRASE, OTHER,
        INTERJECTION, BOUND_NOUN, NOUN_PHRASE, VERB_PHRASE, ADJECTIVE_PHRASE, ADVERBIAL_EXPRESSION, EXPRESSION
    }

    record Category(UUID id, String slug, String name) {}
    record CategoryInput(@NotBlank @Size(max = 80) String name, @NotBlank @Size(max = 60) String slug) {}
    record Meaning(UUID id, String meaningVi) {}
    record Example(@NotBlank @Size(max = 250) String sentenceKo,
                   @NotBlank @Size(max = 250) String translationVi,
                   Integer highlightStart, Integer highlightEnd) {
        Example(String sentenceKo, String translationVi) {
            this(sentenceKo, translationVi, null, null);
        }
    }
    record Summary(UUID id, String hangul, String lemma, PartOfSpeech pos, Level level,
                   String meaningVi, boolean personal, boolean favorite, Publication status, boolean editable) {}
    record Detail(Summary word, String romanization, String note, int version, List<Meaning> meanings,
                  List<Example> examples, List<UUID> categoryIds, UUID illustrationMediaId) {}

    record Write(@NotBlank @Size(max = 100) String hangul, @Size(max = 100) String lemma,
                 @NotNull PartOfSpeech pos, @NotNull Level level, @Size(max = 100) String romanization,
                 @Size(max = 600) String note, @NotNull @Size(min = 1, max = 8) List<@NotBlank @Size(max = 240) String> meanings,
                 @Size(max = 8) List<@NotNull @Valid Example> examples,
                 @Size(max = 8) List<@NotNull UUID> categoryIds, Integer version) {}
    record Stage(@NotNull Publication status) {}
    record Illustration(UUID mediaId, @NotNull Integer version) {}
}
