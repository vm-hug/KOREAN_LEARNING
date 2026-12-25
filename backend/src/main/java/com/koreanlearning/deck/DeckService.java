package com.koreanlearning.deck;

import static com.koreanlearning.deck.DeckDtos.*;

import com.koreanlearning.admin.AdminAudit;
import com.koreanlearning.common.ApiFailure;
import com.koreanlearning.common.Page;
import com.koreanlearning.common.Publication;
import com.koreanlearning.deck.DeckRepository.CardContent;
import com.koreanlearning.deck.DeckRepository.Deck;
import com.koreanlearning.deck.DeckRepository.Scope;
import com.koreanlearning.media.MediaService;
import com.koreanlearning.security.FirebaseIdentity;
import com.koreanlearning.user.UserAccount;
import com.koreanlearning.user.UserAccount.Role;
import com.koreanlearning.user.UserService;
import com.koreanlearning.vocabulary.VocabularyService;
import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;
import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class DeckService {

    private final DeckRepository repo;
    private final UserService users;
    private final VocabularyService vocabulary;
    private final MediaService media;
    private final AdminAudit audit;

    DeckService(DeckRepository repo, UserService users, VocabularyService vocabulary, MediaService media, AdminAudit audit) {
        this.repo = repo;
        this.users = users;
        this.vocabulary = vocabulary;
        this.media = media;
        this.audit = audit;
    }

    Page<Summary> list(FirebaseIdentity identity, Scope scope, String q, UUID category, int page, int size) {
        boolean staff = scope == Scope.STAFF;
        var actor = actor(identity, staff);
        if (q.length() > 120) throw invalid("Từ khóa tối đa 120 ký tự.");
        var result = repo.list(actor.id(),scope,q.strip().toLowerCase(Locale.ROOT),category,page,size);
        return new Page<>(result.items().stream().map(d -> summary(actor,d,staff)).toList(),page,size,result.total());
    }

    Summary detail(FirebaseIdentity identity, UUID id, boolean staff) {
        var actor = actor(identity, staff);
        return summary(actor, accessible(actor.id(),id,staff),staff);
    }

    List<Card> cards(FirebaseIdentity identity, UUID id, boolean staff) {
        var actor = actor(identity, staff);
        var deck = accessible(actor.id(),id,staff);
        return repo.cards(id, !staff && !canStudy(actor.id(),deck));
    }

    MediaService.CoverImage cover(FirebaseIdentity identity, UUID id, boolean staff) {
        var actor = actor(identity, staff);
        UUID cover = accessible(actor.id(),id,staff).cover();
        if (cover == null) throw missing();
        return media.readAuthorizedDeckCover(cover);
    }

    @Transactional
    Summary write(FirebaseIdentity identity, UUID id, boolean staff, Write input) {
        var actor = actor(identity, staff);
        vocabulary.requireCategory(input.categoryId());
        Deck current = id == null ? null : forEdit(actor,id,staff);
        if (current != null && input.version()!=null && input.version()!=current.version()) {
            throw new ApiFailure(HttpStatus.CONFLICT,"DECK_CHANGED","Bộ thẻ đã thay đổi. Hãy tải lại trước khi sửa.");
        }
        if (input.coverMediaId()!=null && (current==null || !input.coverMediaId().equals(current.cover()))) {
            media.requireOwnedDeckCover(actor.id(),input.coverMediaId());
        }
        Access access = current == null ? Access.FREE : current.access();
        if (staff && input.accessType() != null) {
            access = input.accessType();
        }
        Visibility visibility = staff ? Visibility.PUBLISHED_CATALOG : Visibility.PRIVATE;
        if (staff && current != null) visibility = current.visibility();
        if (staff && input.visibility() != null) visibility = input.visibility();
        if (staff && visibility == Visibility.PRIVATE) throw invalid("Chọn cách chia sẻ cho bộ thẻ chung.");
        boolean allowCopy = staff && access == Access.FREE
                && (input.allowCopy() == null ? current != null && current.allowCopy() : input.allowCopy());
        UUID deckId;
        if (id == null) {
            deckId = repo.insert(staff ? null : actor.id(),actor.id(),input,access,visibility,allowCopy);
        } else {
            repo.update(id,input,access,visibility,allowCopy);
            deckId = id;
        }
        return summary(actor,repo.find(deckId,actor.id(),false).orElseThrow(),staff);
    }

    @Transactional
    Summary stage(FirebaseIdentity identity, UUID id, Stage stage) {
        var actor = users.requireStaff(identity);
        Deck deck = forEdit(actor,id,true);
        deck.stage().checkTransition(stage.status(),actor.role());
        if (deck.stage() == stage.status()) return summary(actor,deck,true);
        if (stage.status()==Publication.PUBLISHED && deck.cardCount()==0) {
            throw invalid("Thêm ít nhất một thẻ trước khi xuất bản bộ.");
        }
        repo.stage(id,stage.status());
        audit.recordPublication(actor.id(),AdminAudit.Content.DECK,id,deck.stage(),stage.status());
        return summary(actor,repo.find(id,actor.id(),false).orElseThrow(),true);
    }

    @Transactional
    Summary copy(FirebaseIdentity identity, UUID id) {
        var actor = users.active(identity);
        var original = repo.find(id,actor.id(),true).filter(deck -> readable(actor.id(),deck))
                .orElseThrow(DeckService::missing);
        if (!canCopy(actor.id(),original)) throw ApiFailure.forbidden();
        var input = new Write(original.title(),original.description(),original.level(),original.categoryId(),
                original.cover(),Access.FREE,Visibility.PRIVATE,false,null);
        UUID idCopy = repo.insert(actor.id(),actor.id(),input,Access.FREE,Visibility.PRIVATE,false);
        repo.copyCards(id,idCopy,actor.id());
        return summary(actor,repo.find(idCopy,actor.id(),false).orElseThrow(),false);
    }

    @Transactional
    void archive(FirebaseIdentity identity, UUID id) {
        forEdit(users.active(identity),id,false);
        repo.stage(id,Publication.ARCHIVED);
    }

    @Transactional
    Card addCard(FirebaseIdentity identity, UUID id, boolean staff, AddCard input) {
        var actor = actor(identity, staff);
        Deck deck = forEdit(actor,id,staff);
        if (deck.cardCount() >= 300) throw invalid("Một bộ chứa tối đa 300 thẻ.");
        UUID cardId;
        if (input.wordId() == null) {
            if (input.meaningId()!=null || input.front()==null || input.front().isBlank()
                    || input.back()==null || input.back().isBlank()) throw invalid("Nhập đầy đủ hai mặt của thẻ.");
            cardId = repo.card(new CardContent(staff ? null : actor.id(),null,null,input.direction(),
                    input.front().strip(),input.back().strip(),input.exampleKo(),input.exampleVi()),false);
        } else {
            var word = vocabulary.studyWord(actor.id(),input.wordId(),input.meaningId(),staff);
            boolean koreanFirst = input.direction()==Direction.KO_VI;
            cardId = repo.card(new CardContent(word.canonical() ? null : actor.id(),word.wordId(),word.meaningId(),
                    input.direction(),koreanFirst ? word.korean() : word.vietnamese(),
                    koreanFirst ? word.vietnamese() : word.korean(),word.exampleKo(),word.exampleVi()),word.canonical());
        }
        repo.add(id,cardId,staff && input.preview());
        repo.cardsChanged(id);
        return repo.cards(id,false).stream().filter(c -> c.id().equals(cardId)).findFirst().orElseThrow();
    }

    @Transactional
    List<Card> editCard(FirebaseIdentity identity, UUID id, UUID cardId, boolean staff, EditCard input) {
        forEdit(actor(identity,staff),id,staff);
        var cards = new ArrayList<>(repo.cards(id,false));
        Card card = cards.stream().filter(c -> c.id().equals(cardId)).findFirst().orElseThrow(DeckService::missing);
        if (input.position()!=null) {
            if (input.position()>=cards.size()) throw invalid("Vị trí thẻ nằm ngoài bộ.");
            cards.remove(card);
            cards.add(input.position(),card);
        }
        boolean changed=false;
        for (int i=0; i<cards.size(); i++) {
            Card current = cards.get(i);
            Boolean preview = staff && current.id().equals(cardId) ? input.preview() : null;
            if (current.position()!=i || preview!=null) {
                repo.setPosition(id,current.id(),i,preview);
                changed=true;
            }
        }
        if (changed) repo.cardsChanged(id);
        return repo.cards(id,false);
    }

    @Transactional
    void removeCard(FirebaseIdentity identity, UUID id, UUID card, boolean staff) {
        forEdit(actor(identity,staff),id,staff);
        repo.remove(id,card);
        repo.cardsChanged(id);
    }

    @Transactional
    void save(FirebaseIdentity identity, UUID id, Save input) {
        UUID user = users.active(identity).id();
        accessible(user,id,false);
        repo.save(user,id,input == null ? null : input.favorite());
    }

    void unsave(FirebaseIdentity identity, UUID id) {
        repo.unsave(users.active(identity).id(),id);
    }

    public boolean canStudy(UUID user, UUID id) {
        return repo.find(id,user,false).filter(d -> canStudy(user,d)).isPresent();
    }

    public record StudyPrompt(String front, String back) {}

    public record OfflineAccess(String title, int version, boolean premium, Instant expiresAt) {}
    public record ExportDeck(String title, List<StudyPrompt> cards) {}

    public OfflineAccess offlineAccess(UUID user, UUID id, Instant now) {
        var deck=repo.find(id,user,false).filter(value -> canStudy(user,value)).orElseThrow(DeckService::missing);
        boolean premium=deck.access()==Access.PAID;
        if (!premium && deck.owner()==null && !deck.allowCopy()) {
            throw new ApiFailure(HttpStatus.FORBIDDEN,"OFFLINE_CONTENT_RESTRICTED","Bộ thẻ này chỉ được học trực tuyến.");
        }
        Instant expires=premium ? repo.paidOfflineExpiry(user,id,now.plus(Duration.ofHours(24))).orElseThrow(DeckService::missing)
                : now.plus(Duration.ofDays(7));
        return new OfflineAccess(deck.title(),deck.version(),premium,expires);
    }

    @Transactional(readOnly = true)
    public ExportDeck exportDeck(FirebaseIdentity identity, UUID id) {
        UUID user=users.active(identity).id();
        var deck=repo.find(id,user,false).filter(value -> canStudy(user,value)).orElseThrow(DeckService::missing);
        if (deck.owner()==null && !canCopy(user,deck)) {
            throw new ApiFailure(HttpStatus.FORBIDDEN,"DECK_EXPORT_RESTRICTED","Bộ thẻ này không cho phép xuất PDF.");
        }
        if (deck.cardCount()<1 || deck.cardCount()>200) {
            throw new ApiFailure(HttpStatus.UNPROCESSABLE_ENTITY,"DECK_EXPORT_SIZE","Phiếu từ vựng cần từ 1 đến 200 thẻ.");
        }
        return new ExportDeck(deck.title(),repo.cards(id,false).stream()
                .map(card -> new StudyPrompt(card.front(),card.back())).toList());
    }

    @Transactional(readOnly = true)
    public List<StudyPrompt> studyPrompts(FirebaseIdentity identity, UUID id) {
        UUID user = users.active(identity).id();
        if (!canStudy(user,id)) throw missing();
        return repo.cards(id,false).stream().limit(24).map(c -> new StudyPrompt(c.front(),c.back())).toList();
    }

    public String studyDeckTitle(UUID user, UUID id) {
        return repo.find(id, user, false).filter(deck -> canStudy(user, deck))
                .orElseThrow(DeckService::missing).title();
    }

    @Transactional
    public UUID importTarget(FirebaseIdentity identity, UUID current, String title) {
        var actor = users.active(identity);
        if (current != null) return forEdit(actor,current,false).id();
        var level = actor.level() == null ? UserAccount.Level.BEGINNER : actor.level();
        return write(identity,null,false,new Write(title,null,level,null,null,null,null,null,null)).id();
    }

    @Transactional
    public UUID addImportedWord(FirebaseIdentity identity, UUID deck, UUID word, UUID meaning, boolean reverse) {
        forEdit(users.active(identity),deck,false);
        var direction = reverse ? Direction.VI_KO : Direction.KO_VI;
        return repo.wordCard(deck,word,meaning,direction).orElseGet(() ->
                addCard(identity,deck,false,new AddCard(word,meaning,direction,null,null,null,null,false)).id());
    }

    private Deck accessible(UUID user, UUID id, boolean staff) {
        return repo.find(id,user,false).filter(d -> staff ? d.owner()==null : readable(user,d)).orElseThrow(DeckService::missing);
    }

    private Deck forEdit(UserAccount actor, UUID id, boolean staff) {
        var deck = repo.find(id,actor.id(),true).filter(d -> staff ? d.owner()==null : actor.id().equals(d.owner()))
                .orElseThrow(DeckService::missing);
        if (!editable(actor,deck,staff)) throw ApiFailure.forbidden();
        return deck;
    }

    private UserAccount actor(FirebaseIdentity identity, boolean staff) {
        return staff ? users.requireStaff(identity) : users.active(identity);
    }

    private static boolean readable(UUID user, Deck deck) {
        return deck.stage()==Publication.PUBLISHED && (deck.owner()==null || user.equals(deck.owner()));
    }

    private static boolean canStudy(UUID user, Deck deck) {
        return readable(user,deck) && (deck.access()==Access.FREE || deck.purchased());
    }

    private static boolean canCopy(UUID user, Deck deck) {
        return deck.owner()==null && deck.allowCopy() && canStudy(user,deck);
    }

    private static boolean editable(UserAccount actor, Deck deck, boolean staff) {
        if (!staff) return actor.id().equals(deck.owner()) && deck.stage()!=Publication.ARCHIVED;
        return deck.owner()==null && (actor.role()==Role.ADMIN || actor.id().equals(deck.author())
                && (deck.stage()==Publication.DRAFT || deck.stage()==Publication.IN_REVIEW));
    }

    private static Summary summary(UserAccount user, Deck d, boolean staff) {
        return new Summary(d.id(),d.title(),d.description(),d.level(),d.categoryId(),d.cover(),d.visibility(),d.stage(),
                d.access(),d.version(),d.cardCount(),user.id().equals(d.owner()),editable(user,d,staff),
                canStudy(user.id(),d),d.allowCopy(),canCopy(user.id(),d),d.saved(),d.favorite(),d.purchased(),d.offer());
    }

    private static ApiFailure missing() {
        return new ApiFailure(HttpStatus.NOT_FOUND,"DECK_NOT_FOUND","Không tìm thấy bộ thẻ hoặc thẻ trong bộ.");
    }

    private static ApiFailure invalid(String message) {
        return new ApiFailure(HttpStatus.UNPROCESSABLE_ENTITY,"INVALID_DECK",message);
    }
}
