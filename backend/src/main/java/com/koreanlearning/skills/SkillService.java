package com.koreanlearning.skills;

import static com.koreanlearning.skills.SkillDtos.*;

import com.koreanlearning.admin.AdminAudit;
import com.koreanlearning.common.ApiFailure;
import com.koreanlearning.common.Page;
import com.koreanlearning.common.Publication;
import com.koreanlearning.deck.DeckService;
import com.koreanlearning.learning.WordSuggestion;
import com.koreanlearning.security.FirebaseIdentity;
import com.koreanlearning.user.UserAccount;
import com.koreanlearning.user.UserAccount.Level;
import com.koreanlearning.user.UserAccount.Role;
import com.koreanlearning.user.UserService;
import java.io.ByteArrayInputStream;
import java.io.IOException;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.UUID;
import java.util.function.Function;
import java.util.stream.Collectors;
import javax.sound.sampled.AudioFormat;
import javax.sound.sampled.AudioSystem;
import javax.sound.sampled.UnsupportedAudioFileException;
import org.springframework.core.io.ClassPathResource;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.support.TransactionTemplate;
import org.springframework.web.multipart.MultipartFile;

@Service
class SkillService {
    private static final List<String> STARTER_TEXTS = List.of("학교", "친구", "감사합니다");
    private static final Set<String> SAMPLE_AUDIO = Set.of("listen-01.wav","listen-02.wav");

    private final SkillRepository repo;
    private final UserService users;
    private final DeckService decks;
    private final AdminAudit audit;
    private final ListeningSpeech speech;
    private final TransactionTemplate transactions;

    SkillService(SkillRepository repo, UserService users, DeckService decks, AdminAudit audit,
                 ListeningSpeech speech, TransactionTemplate transactions) {
        this.repo = repo;
        this.users = users;
        this.decks = decks;
        this.audit = audit;
        this.speech = speech;
        this.transactions = transactions;
    }

    List<Lesson> lessons(FirebaseIdentity identity, Level level, boolean staff) {
        var actor = staff ? users.requireStaff(identity) : users.active(identity);
        return repo.lessons(actor.id(),level,staff).stream()
                .filter(row -> !staff || manageable(actor,row.author(),row.lesson().status()))
                .map(SkillRepository.LessonRow::lesson).toList();
    }

    LessonDetail lesson(FirebaseIdentity identity, UUID id) {
        UUID user = users.active(identity).id();
        var row = publicLesson(id,user,false);
        return new LessonDetail(row,repo.exercises(Skill.GRAMMAR,null,id,false).stream().map(this::exerciseView).toList());
    }

    @Transactional
    Lesson completeLesson(FirebaseIdentity identity, UUID id) {
        UUID user = users.active(identity).id();
        var lesson = publicLesson(id,user,true);
        var exercises = repo.exercises(Skill.GRAMMAR,null,id,false);
        if (exercises.stream().anyMatch(row -> !repo.solved(user,row.publicView()))) {
            throw invalid("Hãy trả lời đúng các bài tập của bài học trước khi đánh dấu hoàn thành.");
        }
        repo.complete(user,id,lesson.version());
        return publicLesson(id,user,false);
    }

    List<Exercise> exercises(FirebaseIdentity identity, Skill skill, Level level) {
        users.active(identity);
        return repo.exercises(skill,level,null,false).stream().map(this::exerciseView).toList();
    }

    Page<PracticeMistake> mistakes(FirebaseIdentity identity,int page,int size) {
        return repo.mistakes(users.active(identity).id(),page,size);
    }

    Exercise exercise(FirebaseIdentity identity, UUID id) {
        return exerciseView(publicExercise(id,users.active(identity).id(),false));
    }

    Audio audio(FirebaseIdentity identity, UUID id, int version) {
        var row = publicExercise(id,users.active(identity).id(),false);
        checkVersion(row.publicView().version(),version);
        return listeningAudio(row);
    }

    @Transactional
    Feedback submit(FirebaseIdentity identity, UUID id, Attempt input) {
        UUID user = users.active(identity).id();
        var row = publicExercise(id,user,true);
        var exercise = row.publicView();
        boolean sentence = exercise.skill() == Skill.SENTENCE;
        if (sentence != (input.tokenIds() != null) || sentence == (input.text() != null)) {
            throw invalid("Hãy gửi đúng dạng câu trả lời của bài tập.");
        }
        String answer = sentence ? String.join(" ",input.tokenIds()) : WordSuggestion.text(input.text(),250,true);
        var previous = repo.attempt(input.eventId());
        if (previous.isPresent()) return saved(previous.get(),user,id,input.version(),answer);
        checkVersion(exercise.version(),input.version());

        Feedback result;
        if (sentence) {
            Map<String,Token> tokens = exercise.tokens().stream()
                    .collect(Collectors.toMap(token -> publicToken(exercise.id(),token.id()),Function.identity()));
            if (input.tokenIds().size() != tokens.size() || !new HashSet<>(input.tokenIds()).equals(tokens.keySet())) {
                throw invalid("Hãy xếp đủ các thẻ, mỗi thẻ đúng một lần.");
            }
            var originalOrder = input.tokenIds().stream().map(token -> tokens.get(token).id()).toList();
            boolean correct = row.orders().contains(originalOrder);
            String shown = sentenceText(input.tokenIds(),tokens);
            String expected = sentenceText(row.orders().getFirst().stream()
                    .map(token -> publicToken(exercise.id(),token)).toList(),tokens);
            result = feedback(input.eventId(),correct,shown,correct ? shown : expected,row.explanation());
        } else {
            if (exercise.skill() == Skill.LISTENING && !audioAvailable(row)) throw noAudio();
            boolean correct = row.texts().stream().anyMatch(value -> normalize(value).equals(normalize(answer)));
            result = feedback(input.eventId(),correct,answer,correct ? answer : row.texts().getFirst(),row.explanation());
        }
        repo.recordAttempt(user,id,input.version(),answer,result);
        return saved(repo.attempt(input.eventId()).orElseThrow(),user,id,input.version(),answer);
    }

    @Transactional
    Lesson saveLesson(FirebaseIdentity identity, UUID id, LessonWrite input) {
        var actor = users.requireStaff(identity);
        if (id != null) {
            var before = repo.lesson(id,actor.id(),true).orElseThrow(SkillService::missing);
            editable(actor,before.author(),before.lesson().status(),before.lesson().version(),input.version());
            if (before.lesson().level() != input.level() && !repo.exercises(Skill.GRAMMAR,null,id,true).isEmpty()) {
                throw invalid("Trình độ của bài học phải khớp các bài tập đã gắn.");
            }
        }
        var examples = input.examples().stream().map(example -> new Example(korean(example.korean(),250),
                WordSuggestion.text(example.vietnamese(),250,true))).toList();
        writeLessonText(input);
        var related = input.relatedWords() == null ? List.<String>of()
                : input.relatedWords().stream().map(item -> korean(item,100)).distinct().toList();
        UUID written = repo.writeLesson(id == null ? UUID.randomUUID() : id,actor.id(),input,examples,related);
        return repo.lesson(written,actor.id(),false).orElseThrow().lesson();
    }

    @Transactional
    Lesson publishLesson(FirebaseIdentity identity, UUID id, StatusChange input) {
        var actor = users.requireStaff(identity);
        var row = repo.lesson(id,actor.id(),true).orElseThrow(SkillService::missing);
        transition(actor,row.author(),row.lesson().status(),row.lesson().version(),input);
        if (row.lesson().status() != input.status()) {
            if (input.status() == Publication.PUBLISHED && repo.exercises(Skill.GRAMMAR,null,id,true).stream()
                    .noneMatch(exercise -> exercise.status() == Publication.PUBLISHED)) {
                throw invalid("Hãy xuất bản ít nhất một bài tập trước khi xuất bản bài ngữ pháp.");
            }
            repo.lessonStatus(id,input.status());
            audit.recordPublication(actor.id(),AdminAudit.Content.GRAMMAR,id,row.lesson().status(),input.status());
        }
        return repo.lesson(id,actor.id(),false).orElseThrow().lesson();
    }

    List<StaffExercise> staffExercises(FirebaseIdentity identity) {
        var actor = users.requireStaff(identity);
        return repo.exercises(null,null,null,true).stream()
                .filter(row -> manageable(actor,row.author(),row.status())).map(this::staffView).toList();
    }

    @Transactional
    StaffExercise saveExercise(FirebaseIdentity identity, UUID id, ExerciseWrite input) {
        var actor = users.requireStaff(identity);
        if (id != null) {
            var before = repo.exercise(id,true).orElseThrow(SkillService::missing);
            editable(actor,before.author(),before.status(),before.publicView().version(),input.version());
            if (before.publicView().skill() != input.skill() || !Objects.equals(before.publicView().lessonId(),input.lessonId())) {
                throw invalid("Loại bài và bài ngữ pháp liên kết được đặt khi tạo.");
            }
        }
        validateParent(actor,input);
        var tokens = validateTokens(input);
        var answers = input.acceptedTexts().stream().map(value -> korean(value,250)).toList();
        if (input.skill() == Skill.SENTENCE ? !answers.isEmpty() : answers.isEmpty()
                || answers.stream().anyMatch(value -> normalize(value).isEmpty())) {
            throw invalid("Hãy điền dạng đáp án phù hợp với loại bài tập.");
        }
        WordSuggestion.text(input.prompt(),400,true);
        WordSuggestion.text(input.explanation(),1200,true);
        UUID written = id == null ? UUID.randomUUID() : id;
        Map<String,String> ids = tokens.stream().collect(Collectors.toMap(Token::id,token -> UUID.randomUUID().toString().replace("-","")));
        var storedTokens = tokens.stream().map(token -> new Token(ids.get(token.id()),token.text())).toList();
        var storedOrders = input.acceptedOrders().stream().map(order -> order.stream().map(ids::get).toList()).toList();
        repo.writeExercise(written,actor.id(),input,storedTokens,storedOrders,answers);
        return staffView(repo.exercise(written,false).orElseThrow());
    }

    @Transactional
    StaffExercise publishExercise(FirebaseIdentity identity, UUID id, StatusChange input) {
        var actor = users.requireStaff(identity);
        var row = repo.exercise(id,true).orElseThrow(SkillService::missing);
        transition(actor,row.author(),row.status(),row.publicView().version(),input);
        if (row.status() != input.status()) {
            if (input.status() == Publication.PUBLISHED && row.publicView().skill() == Skill.LISTENING && !audioAvailable(row)) {
                throw invalid("Thêm audio tiếng Hàn trước khi xuất bản bài nghe.");
            }
            UUID lesson = row.publicView().lessonId();
            if (lesson != null) {
                var parent = repo.lesson(lesson,actor.id(),true).orElseThrow(SkillService::missing).lesson();
                if (row.status() == Publication.PUBLISHED && parent.status() == Publication.PUBLISHED
                        && repo.exercises(Skill.GRAMMAR,null,lesson,false).size() == 1) {
                    throw invalid("Hãy lưu trữ bài học hoặc xuất bản bài tập khác trước khi gỡ bài tập cuối.");
                }
            }
            UUID affected = row.status() == Publication.PUBLISHED || input.status() == Publication.PUBLISHED ? lesson : null;
            repo.exerciseStatus(id,affected,input.status());
            audit.recordPublication(actor.id(),AdminAudit.Content.EXERCISE,id,row.status(),input.status());
        }
        return staffView(repo.exercise(id,false).orElseThrow());
    }

    @Transactional
    StaffExercise uploadAudio(FirebaseIdentity identity, UUID id, int version, MultipartFile file) {
        var actor = users.requireStaff(identity);
        var row = repo.exercise(id,true).orElseThrow(SkillService::missing);
        editable(actor,row.author(),row.status(),row.publicView().version(),version);
        if (row.publicView().skill() != Skill.LISTENING || file.isEmpty() || file.getSize() > 3_000_000) {
            throw invalid("Chọn audio WAV PCM cho bài nghe, tối đa 3 MB.");
        }
        try {
            byte[] data = file.getBytes();
            try (var stream = AudioSystem.getAudioInputStream(new ByteArrayInputStream(data))) {
                var format = stream.getFormat();
                double seconds = stream.getFrameLength() / (double) format.getFrameRate();
                if (!AudioFormat.Encoding.PCM_SIGNED.equals(format.getEncoding()) || format.getSampleSizeInBits() != 16
                        || !Set.of(1,2).contains(format.getChannels()) || format.getSampleRate() < 8000
                        || format.getSampleRate() > 48000 || seconds < .3 || seconds > 30
                        || stream.readAllBytes().length != stream.getFrameLength() * format.getFrameSize()) {
                    throw invalid("Audio cần là WAV PCM 16 bit, dài 0,3 đến 30 giây.");
                }
            }
            repo.storeAudio(id,new Audio(data,"audio/wav"));
            return staffView(repo.exercise(id,false).orElseThrow());
        } catch (IOException | UnsupportedAudioFileException error) {
            throw invalid("Không đọc được file WAV.");
        }
    }

    StaffExercise synthesizeAudio(FirebaseIdentity identity, UUID id, int version) {
        var actor = users.requireStaff(identity);
        var row = repo.exercise(id,false).orElseThrow(SkillService::missing);
        editable(actor,row.author(),row.status(),row.publicView().version(),version);
        if (row.publicView().skill() != Skill.LISTENING) throw invalid("Chỉ bài nghe mới có audio.");
        Audio audio = speech.synthesize(row.texts().getFirst());
        return transactions.execute(tx -> {
            var current = repo.exercise(id,true).orElseThrow(SkillService::missing);
            editable(actor,current.author(),current.status(),current.publicView().version(),version);
            repo.storeAudio(id,audio);
            return staffView(repo.exercise(id,false).orElseThrow());
        });
    }

    WritingTemplates writingTemplates(FirebaseIdentity identity, UUID deck, String text) {
        users.active(identity);
        List<String> examples;
        if (deck != null) {
            examples = decks.studyPrompts(identity,deck).stream().flatMap(card -> java.util.stream.Stream.of(card.front(),card.back()))
                    .map(String::strip).filter(value -> value.length() <= 80 && WordSuggestion.hasHangul(value))
                    .distinct().limit(20).toList();
        } else if (text != null) {
            examples = List.of(korean(text,80));
        } else {
            examples = STARTER_TEXTS;
        }
        return new WritingTemplates(examples,"GLYPH_OUTLINE",deck == null ? "Học Hàn" : "Bộ thẻ của bạn");
    }

    @Transactional
    WritingResult writeAttempt(FirebaseIdentity identity, WritingAttempt input) {
        UUID user = users.active(identity).id();
        String text = korean(input.text(),80);
        if (input.deckId() != null && !writingTemplates(identity,input.deckId(),null).texts().contains(text)) {
            throw invalid("Từ luyện viết cần thuộc bộ thẻ đã chọn. Đổi nguồn để luyện văn bản tự nhập.");
        }
        int count = (int) text.codePoints().filter(code -> Character.UnicodeScript.of(code) == Character.UnicodeScript.HANGUL).count();
        if (count != input.characterCount()) throw invalid("Hãy luyện hết chữ Hàn trong mẫu trước khi lưu.");
        return repo.write(user,input,text,count);
    }

    private Audio listeningAudio(SkillRepository.ExerciseRow row) {
        if (!audioAvailable(row)) throw noAudio();
        var uploaded = repo.uploadedAudio(row.publicView().id());
        if (uploaded.isPresent()) return uploaded.get();
        if (!bundledAudio(row.audioAsset())) throw noAudio();
        try (var stream = new ClassPathResource("phase4/" + row.audioAsset()).getInputStream()) {
            return new Audio(stream.readAllBytes(),"audio/wav");
        } catch (IOException error) { throw noAudio(); }
    }

    private boolean audioAvailable(SkillRepository.ExerciseRow row) {
        return row.publicView().skill() == Skill.LISTENING && row.publicView().audioAvailable()
                && (bundledAudio(row.audioAsset()) || row.uploadedAudio());
    }

    private static String audioCredit(SkillRepository.ExerciseRow row) {
        return !row.uploadedAudio() && bundledAudio(row.audioAsset())
                ? "HappyMidnight · Wikimedia Commons · CC BY-SA 4.0" : null;
    }

    private static boolean bundledAudio(String asset) {
        return asset != null && SAMPLE_AUDIO.contains(asset) && new ClassPathResource("phase4/" + asset).exists();
    }

    private Exercise exerciseView(SkillRepository.ExerciseRow row) {
        var value = row.publicView();
        List<Token> shuffled = value.tokens().stream().sorted(java.util.Comparator
                .comparing(token -> publicToken(value.id(),token.id())))
                .toList();
        if (shuffled.size() > 1 && row.orders().contains(shuffled.stream().map(Token::id).toList())) {
            for (int shift=1; shift<shuffled.size(); shift++) {
                var rotation = new java.util.ArrayList<>(shuffled);
                java.util.Collections.rotate(rotation,shift);
                if (!row.orders().contains(rotation.stream().map(Token::id).toList())) {
                    shuffled = List.copyOf(rotation);
                    break;
                }
            }
        }
        var visible = shuffled.stream().map(token -> new Token(publicToken(value.id(),token.id()),token.text())).toList();
        return new Exercise(value.id(),value.skill(),value.level(),value.lessonId(),value.prompt(),visible,
                audioAvailable(row),value.version(),audioCredit(row));
    }

    private StaffExercise staffView(SkillRepository.ExerciseRow row) {
        var value = row.publicView();
        return new StaffExercise(new Exercise(value.id(),value.skill(),value.level(),value.lessonId(),value.prompt(),
                value.tokens(),audioAvailable(row),value.version(),audioCredit(row)),row.explanation(),row.orders(),row.texts(),row.status(),
                value.skill() == Skill.LISTENING && speech.enabled());
    }

    private Lesson publicLesson(UUID id, UUID user, boolean lock) {
        return repo.lesson(id,user,lock).map(SkillRepository.LessonRow::lesson)
                .filter(row -> row.status() == Publication.PUBLISHED).orElseThrow(SkillService::missing);
    }

    private SkillRepository.ExerciseRow publicExercise(UUID id, UUID user, boolean lock) {
        var row = repo.exercise(id,lock).filter(value -> value.status() == Publication.PUBLISHED)
                .orElseThrow(SkillService::missing);
        if (row.publicView().lessonId() != null) publicLesson(row.publicView().lessonId(),user,false);
        return row;
    }

    private void validateParent(UserAccount actor, ExerciseWrite input) {
        if ((input.skill() == Skill.GRAMMAR) != (input.lessonId() != null)) {
            throw invalid("Bài tập ngữ pháp cần liên kết một bài học.");
        }
        if (input.lessonId() != null) {
            var parent = repo.lesson(input.lessonId(),actor.id(),true).orElseThrow(SkillService::missing);
            if (!manageable(actor,parent.author(),parent.lesson().status()) || parent.lesson().level() != input.level()
                    || parent.lesson().status() == Publication.ARCHIVED) {
                throw invalid("Bài học cần cùng trình độ và còn hiệu lực.");
            }
        }
    }

    private static List<Token> validateTokens(ExerciseWrite input) {
        if (input.skill() != Skill.SENTENCE) {
            if (!input.tokens().isEmpty() || !input.acceptedOrders().isEmpty()) throw invalid("Chỉ bài xếp câu dùng thẻ.");
            return List.of();
        }
        var tokens = input.tokens().stream().map(token -> {
            if (!token.id().matches("[a-zA-Z0-9_-]+")) throw invalid("Mã thẻ xếp câu không hợp lệ.");
            return new Token(token.id(),WordSuggestion.text(token.text(),100,true));
        }).toList();
        var ids = tokens.stream().map(Token::id).collect(Collectors.toSet());
        if (tokens.size() < 2 || ids.size() != tokens.size() || input.acceptedOrders().isEmpty()
                || input.acceptedOrders().stream().anyMatch(order -> order.size() != ids.size() || !new HashSet<>(order).equals(ids))) {
            throw invalid("Mỗi thứ tự đáp án phải chứa đủ các mã thẻ khác nhau.");
        }
        return tokens;
    }

    private static boolean manageable(UserAccount actor, UUID author, Publication status) {
        return actor.role() == Role.ADMIN || actor.id().equals(author) || status == Publication.PUBLISHED;
    }

    private static void editable(UserAccount actor, UUID author, Publication status, int current, Integer version) {
        if (actor.role() != Role.ADMIN && !actor.id().equals(author)) throw ApiFailure.forbidden();
        if (status != Publication.DRAFT || version == null) throw conflict();
        checkVersion(current,version);
    }

    private static void transition(UserAccount actor, UUID author, Publication status, int version, StatusChange input) {
        if (actor.role() != Role.ADMIN && !actor.id().equals(author)) throw ApiFailure.forbidden();
        checkVersion(version,input.version());
        status.checkTransition(input.status(),actor.role());
    }

    private static void writeLessonText(LessonWrite input) {
        WordSuggestion.text(input.title(),120,true);
        WordSuggestion.text(input.topic(),80,true);
        WordSuggestion.text(input.explanationVi(),5000,true);
    }

    private static Feedback saved(SkillRepository.SavedAttempt saved, UUID user, UUID id, int version, String answer) {
        if (!saved.user().equals(user) || !saved.exercise().equals(id) || saved.version() != version || !saved.answer().equals(answer)) {
            throw conflict();
        }
        return saved.result();
    }

    static String korean(String input, int max) {
        String value = WordSuggestion.text(input,max,true);
        if (!WordSuggestion.hasHangul(value)) throw invalid("Hãy nhập văn bản có chữ Hàn.");
        return value;
    }

    static String normalize(String value) {
        return WordSuggestion.normalize(value).replaceAll("[\\p{P}\\p{Z}\\s]+","").strip();
    }

    private static String publicToken(UUID exercise, String token) {
        return UUID.nameUUIDFromBytes((exercise + ":" + token).getBytes(java.nio.charset.StandardCharsets.UTF_8))
                .toString().replace("-","");
    }

    private static String sentenceText(List<String> ids, Map<String,Token> tokens) {
        return ids.stream().map(id -> tokens.get(id).text()).collect(Collectors.joining(" "));
    }

    private static Feedback feedback(UUID id, boolean correct, String answer, String expected, String explanation) {
        String typed = normalize(answer);
        String target = normalize(expected);
        int difference = 0;
        while (difference < Math.min(typed.length(),target.length()) && typed.charAt(difference) == target.charAt(difference)) difference++;
        return new Feedback(id,correct,answer,expected,explanation,correct ? -1 : difference);
    }

    private static void checkVersion(int current, int version) {
        if (current != version) throw conflict();
    }

    static ApiFailure invalid(String message) { return new ApiFailure(HttpStatus.UNPROCESSABLE_ENTITY,"SKILL_INVALID",message); }
    static ApiFailure conflict() {
        return new ApiFailure(HttpStatus.CONFLICT,"SKILL_CHANGED","Nội dung đã thay đổi hoặc mã gửi đã được dùng. Hãy tải lại.");
    }
    private static ApiFailure missing() {
        return new ApiFailure(HttpStatus.NOT_FOUND,"SKILL_NOT_FOUND","Không tìm thấy nội dung học.");
    }
    private static ApiFailure noAudio() {
        return new ApiFailure(HttpStatus.SERVICE_UNAVAILABLE,"SKILL_AUDIO_UNAVAILABLE","Audio tiếng Hàn chưa khả dụng. Bạn có thể chọn bài khác.");
    }
}
