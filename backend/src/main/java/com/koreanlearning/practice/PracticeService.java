package com.koreanlearning.practice;

import static com.koreanlearning.practice.PracticeDtos.*;

import com.koreanlearning.admin.AdminAudit;
import com.koreanlearning.common.ApiFailure;
import com.koreanlearning.common.Page;
import com.koreanlearning.common.Publication;
import com.koreanlearning.deck.DeckService;
import com.koreanlearning.learning.WordSuggestion;
import com.koreanlearning.practice.PracticeRepository.Attempt;
import com.koreanlearning.practice.PracticeRepository.Material;
import com.koreanlearning.security.FirebaseIdentity;
import com.koreanlearning.user.UserAccount;
import com.koreanlearning.user.UserAccount.Level;
import com.koreanlearning.user.UserAccount.Role;
import com.koreanlearning.user.UserService;
import com.koreanlearning.vocabulary.VocabularyService;
import java.io.ByteArrayInputStream;
import java.io.IOException;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.EnumMap;
import java.util.UUID;
import javax.sound.sampled.AudioFileFormat;
import javax.sound.sampled.AudioFormat;
import javax.sound.sampled.AudioSystem;
import javax.sound.sampled.UnsupportedAudioFileException;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.multipart.MultipartFile;

@Service
class PracticeService {
    private final PracticeRepository repo;
    private final UserService users;
    private final AdminAudit audit;
    private final VocabularyService vocabulary;
    private final DeckService decks;
    private final Clock clock;

    PracticeService(PracticeRepository repo, UserService users, AdminAudit audit,
                    VocabularyService vocabulary, DeckService decks, Clock clock) {
        this.repo = repo;
        this.users = users;
        this.audit = audit;
        this.vocabulary = vocabulary;
        this.decks = decks;
        this.clock = clock;
    }

    Page<Summary> catalog(FirebaseIdentity identity, Kind kind, Level level, Integer band, int page, int size) {
        if (band != null && band != 1 && band != 2) throw invalid("Chọn TOPIK I hoặc TOPIK II.");
        return repo.catalog(users.active(identity).id(),kind,level,band,page,size);
    }

    Story story(FirebaseIdentity identity, UUID id) {
        UUID user = users.active(identity).id();
        var row = published(id,Kind.STORY,false);
        var summary = row.metadata().summary();
        int version = row.metadata().version();
        var data = new Summary(id,summary.kind(),summary.title(),summary.level(),summary.topic(),null,null,
                summary.paragraphCount(),summary.questionCount(),repo.progress(user,id,version));
        return new Story(data,version,row.source(),row.paragraphs(),row.metadata().audioAvailable());
    }

    Exam exam(FirebaseIdentity identity, UUID id) {
        UUID user = users.active(identity).id();
        var row = published(id,Kind.TOPIK,false);
        var history = repo.history(user,id).stream().map(attempt -> new AttemptHistory(attempt.id(),
                attempt.startedAt(),attempt.submittedAt(),attempt.submittedAt() == null ? null : score(attempt).score(),
                attempt.questions().size())).toList();
        return new Exam(row.metadata().summary(),row.source(),history);
    }

    @Transactional
    Progress read(FirebaseIdentity identity, UUID id, ProgressInput input) {
        UUID user = users.active(identity).id();
        var row = published(id,Kind.STORY,true);
        version(row,input.version());
        int total = row.paragraphs().size();
        if (input.paragraphsRead() > total) throw invalid("Vị trí đọc vượt quá số đoạn trong truyện.");
        int read = repo.progress(user,id,input.version(),input.paragraphsRead());
        return new Progress(read,read == total);
    }

    @Transactional
    SavedWord saveWord(FirebaseIdentity identity, UUID id, SaveWord input) {
        var row = published(id,Kind.STORY,true);
        version(row,input.version());
        if (input.paragraph() >= row.paragraphs().size()
                || input.word() >= row.paragraphs().get(input.paragraph()).words().size()) {
            throw invalid("Chọn từ có trong truyện.");
        }
        var word = row.paragraphs().get(input.paragraph()).words().get(input.word());
        var link = vocabulary.saveSuggestion(identity,new WordSuggestion(word.korean(),word.korean(),"OTHER",
                word.vietnamese(),"",""));
        UUID deck = input.deckId();
        if (deck != null) {
            decks.addImportedWord(identity,deck,link.wordId(),link.meaningId(),input.reverse());
        }
        return new SavedWord(link.wordId(),deck);
    }

    byte[] audio(FirebaseIdentity identity, UUID id, int version) {
        users.active(identity);
        version(published(id,Kind.STORY,false),version);
        return repo.audio(id,version).orElseThrow(PracticeService::missing);
    }

    @Transactional
    AttemptView start(FirebaseIdentity identity, UUID id, Kind kind) {
        UUID user = users.active(identity).id();
        var material = published(id,kind,true);
        Instant now = clock.instant();
        var active = repo.active(user,id).orElse(null);
        if (active != null) {
            if (expired(active,now) || active.materialVersion() != material.metadata().version()) {
                repo.submit(active.id(),now);
                active = repo.attempt(user,active.id()).orElseThrow();
            }
            return view(kind,active,now);
        }
        UUID attempt = UUID.randomUUID();
        Integer minutes = material.metadata().summary().minutes();
        repo.start(user,attempt,material,now,minutes == null ? null : now.plus(Duration.ofMinutes(minutes)));
        return view(kind,repo.attempt(user,attempt).orElseThrow(),now);
    }

    @Transactional
    AttemptView attempt(FirebaseIdentity identity, UUID id, Choice choice, boolean submit) {
        UUID user = users.active(identity).id();
        var current = repo.attempt(user,id).orElseThrow(PracticeService::missing);
        var material = published(current.materialId(),null,false);
        Kind kind = material.metadata().summary().kind();
        Instant now = clock.instant();
        if (current.submittedAt() != null) return view(kind,current,now);
        if (submit || expired(current,now) || current.materialVersion() != material.metadata().version()) {
            repo.submit(id,now);
        } else if (choice != null) {
            if (choice.question() >= current.questions().size()
                    || choice.option() >= current.questions().get(choice.question()).options().size()) {
                throw invalid("Lựa chọn không thuộc câu hỏi.");
            }
            repo.choose(id,choice.question(),choice.option());
        } else {
            return view(kind,current,now);
        }
        return view(kind,repo.attempt(user,id).orElseThrow(),now);
    }

    Page<StaffSummary> staff(FirebaseIdentity identity, Kind kind, int page, int size) {
        var actor = users.requireStaff(identity);
        return repo.staff(kind,actor.role() == Role.ADMIN ? null : actor.id(),page,size);
    }

    StaffDetail detail(FirebaseIdentity identity, UUID id) {
        return detail(managed(users.requireStaff(identity),id,false));
    }

    @Transactional
    StaffDetail save(FirebaseIdentity identity, UUID id, MaterialWrite input) {
        var actor = users.requireStaff(identity);
        if (id != null) {
            var current = managed(actor,id,true);
            editable(current,input.version());
            if (input.kind() != current.metadata().summary().kind()) throw invalid("Loại nội dung được đặt khi tạo.");
        }
        if (input.kind() == Kind.STORY && (input.paragraphs().isEmpty() || input.minutes() != null || input.topikBand() != null)
                || input.kind() == Kind.TOPIK && (input.minutes() == null || input.topikBand() == null
                                                   || !input.paragraphs().isEmpty())) {
            throw invalid("Truyện cần đoạn đọc. Đề TOPIK cần cấp đề, thời lượng và câu hỏi.");
        }
        for (var question : input.questions()) {
            if (question.correctIndex() >= question.options().size()
                    || question.options().stream().map(String::strip).distinct().count() != question.options().size()) {
                throw invalid("Chọn một đáp án đúng có trong các lựa chọn khác nhau.");
            }
            if (input.kind() == Kind.STORY && question.skill() != Skill.READING) {
                throw invalid("Câu hỏi của truyện thuộc kỹ năng đọc hiểu.");
            }
        }
        for (var paragraph : input.paragraphs()) {
            for (var word : paragraph.words()) {
                new WordSuggestion(word.korean(),word.korean(),"OTHER",word.vietnamese(),"","").checked();
            }
        }
        UUID saved = id == null ? UUID.randomUUID() : id;
        repo.write(saved,actor.id(),input,id == null);
        return detail(repo.material(saved,false).orElseThrow());
    }

    @Transactional
    StaffDetail stage(FirebaseIdentity identity, UUID id, Stage input) {
        var actor = users.requireStaff(identity);
        var material = managed(actor,id,true);
        version(material,input.version());
        var previous = material.metadata().status();
        if (previous != input.status()) {
            previous.checkTransition(input.status(),actor.role());
            repo.publish(id,input.status());
            var type = material.metadata().summary().kind() == Kind.STORY
                    ? AdminAudit.Content.STORY : AdminAudit.Content.TOPIK;
            audit.recordPublication(actor.id(),type,id,previous,input.status());
        }
        return detail(repo.material(id,false).orElseThrow());
    }

    @Transactional
    StaffDetail upload(FirebaseIdentity identity, UUID id, int version, MultipartFile file) {
        var actor = users.requireStaff(identity);
        var material = managed(actor,id,true);
        editable(material,version);
        if (material.metadata().summary().kind() != Kind.STORY || file.isEmpty() || file.getSize() > 8_000_000) {
            throw invalid("Chọn tệp WAV PCM 16 bit cho truyện, tối đa 8 MB.");
        }
        try {
            byte[] data = file.getBytes();
            var input = new ByteArrayInputStream(data);
            var type = AudioSystem.getAudioFileFormat(input).getType();
            try (var stream = AudioSystem.getAudioInputStream(new ByteArrayInputStream(data))) {
                var format = stream.getFormat();
                double seconds = stream.getFrameLength() / (double) format.getFrameRate();
                if (!AudioFileFormat.Type.WAVE.equals(type) || !AudioFormat.Encoding.PCM_SIGNED.equals(format.getEncoding())
                        || format.getSampleSizeInBits() != 16 || format.getChannels() < 1 || format.getChannels() > 2
                        || format.getSampleRate() < 8000 || format.getSampleRate() > 48000
                        || seconds < 0.3 || seconds > 120
                        || stream.readAllBytes().length != stream.getFrameLength() * format.getFrameSize()) {
                    throw invalid("Audio cần là WAV PCM 16 bit, dài từ 0,3 đến 120 giây.");
                }
            }
            repo.audio(id,data);
            return detail(repo.material(id,false).orElseThrow());
        } catch (IOException | UnsupportedAudioFileException error) {
            throw invalid("Không đọc được tệp WAV.");
        }
    }

    private Material published(UUID id, Kind kind, boolean lock) {
        var content = repo.material(id,lock).orElseThrow(PracticeService::missing);
        if (content.metadata().status() != Publication.PUBLISHED
                || kind != null && content.metadata().summary().kind() != kind) throw missing();
        return content;
    }

    private Material managed(UserAccount actor, UUID id, boolean lock) {
        var content = repo.material(id,lock).orElseThrow(PracticeService::missing);
        if (actor.role() != Role.ADMIN && !actor.id().equals(content.author())) throw missing();
        return content;
    }

    private static StaffDetail detail(Material row) {
        return new StaffDetail(row.metadata(),row.source(),row.paragraphs(),row.questions());
    }

    private static void editable(Material row, Integer expected) {
        version(row,expected);
        if (row.metadata().status() != Publication.DRAFT) throw invalid("Chuyển nội dung về bản nháp trước khi sửa.");
    }

    private static void version(Material row, Integer expected) {
        if (expected == null || expected != row.metadata().version()) {
            throw new ApiFailure(HttpStatus.CONFLICT,"PRACTICE_CHANGED","Nội dung đã thay đổi. Hãy tải lại.");
        }
    }

    private static boolean expired(Attempt row, Instant now) {
        return row.expiresAt() != null && !now.isBefore(row.expiresAt());
    }

    private static AttemptView view(Kind kind, Attempt row, Instant now) {
        Long remaining = row.expiresAt() == null ? null
                : Math.max(0,(Duration.between(now,row.expiresAt()).toMillis()+999)/1000);
        var questions = row.questions().stream()
                .map(q -> new QuestionView(q.skill(),q.prompt(),q.passage(),q.options())).toList();
        return new AttemptView(row.id(),row.materialId(),kind,row.title(),row.expiresAt(),remaining,row.submittedAt(),
                row.answers(),questions,row.submittedAt() == null ? null : score(row));
    }

    private static Report score(Attempt attempt) {
        var feedback = new ArrayList<QuestionResult>();
        var skills = new EnumMap<Skill,SkillScore>(Skill.class);
        int correct = 0;
        for (var question : attempt.questions()) {
            int index = feedback.size();
            int awarded = question.correctIndex().equals(attempt.answers().get(index)) ? 1 : 0;
            correct += awarded;
            feedback.add(new QuestionResult(index,question.correctIndex(),question.explanation()));
            var current = skills.getOrDefault(question.skill(),new SkillScore(question.skill(),0,0));
            skills.put(question.skill(),new SkillScore(question.skill(),current.score()+awarded,current.total()+1));
        }
        return new Report(correct,feedback.size(),feedback,skills.values().stream().toList());
    }

    private static ApiFailure invalid(String message) {
        return new ApiFailure(HttpStatus.UNPROCESSABLE_ENTITY,"PRACTICE_INVALID",message);
    }

    private static ApiFailure missing() {
        return new ApiFailure(HttpStatus.NOT_FOUND,"PRACTICE_NOT_FOUND","Không tìm thấy nội dung hoặc lượt làm bài.");
    }
}
