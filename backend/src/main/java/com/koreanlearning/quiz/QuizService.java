package com.koreanlearning.quiz;

import static com.koreanlearning.quiz.QuizDtos.*;

import com.koreanlearning.common.ApiFailure;
import com.koreanlearning.common.Page;
import com.koreanlearning.deck.DeckService;
import com.koreanlearning.learning.WordSuggestion;
import com.koreanlearning.review.WeeklyReviewPool;
import com.koreanlearning.review.WeeklyReviewPool.Entry;
import com.koreanlearning.security.FirebaseIdentity;
import com.koreanlearning.user.UserService;
import java.time.Clock;
import java.time.DayOfWeek;
import java.time.Duration;
import java.time.LocalDate;
import java.time.ZoneId;
import java.time.temporal.TemporalAdjusters;
import java.util.ArrayList;
import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.stream.Collectors;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.HttpStatus;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
class QuizService {
    private static final Logger LOGGER = LoggerFactory.getLogger(QuizService.class);
    private static final int MIN_POOL = 2;
    private static final int FULL_POOL = 10;
    private static final int MAX_QUESTIONS = 20;

    private final QuizRepository repo;
    private final WeeklyReviewPool reviews;
    private final UserService users;
    private final Clock clock;
    private final DeckService decks;

    QuizService(QuizRepository repo, WeeklyReviewPool reviews, UserService users, Clock clock, DeckService decks) {
        this.repo = repo;
        this.reviews = reviews;
        this.users = users;
        this.clock = clock;
        this.decks = decks;
    }

    Weekly weekly(FirebaseIdentity identity, boolean build) {
        var learner = users.active(identity);
        ZoneId zone = ZoneId.of(users.settings(identity).timezone());
        return weekly(learner.id(),zone,build);
    }

    private Weekly weekly(UUID user, ZoneId zone, boolean build) {
        LocalDate start = LocalDate.now(clock.withZone(zone)).with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY));
        var existing = repo.weekly(user,start);
        if (existing.isPresent()) return summary(user,existing.get());
        var pool = pool(user,start,zone);
        if (build && pool.size() >= MIN_POOL) {
            repo.create(user,start,zone.getId(),snapshot(pool));
            return summary(user,repo.weekly(user,start).orElseThrow());
        }
        return new Weekly(null,start,zone.getId(),availability(pool.size()),0,pool.size(),null,null);
    }

    @Scheduled(fixedDelayString="${app.quiz.scheduler-ms:900000}",initialDelayString="${app.quiz.scheduler-ms:900000}")
    void schedule() {
        for (var learner : reviews.recentLearners(clock.instant().minus(Duration.ofDays(8)))) {
            try {
                ZoneId zone = ZoneId.of(learner.timezone());
                if (LocalDate.now(clock.withZone(zone)).getDayOfWeek() == DayOfWeek.SUNDAY) {
                    weekly(learner.id(),zone,true);
                }
            } catch (RuntimeException error) {
                LOGGER.warn("Unable to prepare a weekly quiz ({})",error.getClass().getSimpleName());
            }
        }
    }

    @Transactional
    Attempt start(FirebaseIdentity who, UUID id) {
        UUID user = users.active(who).id();
        requireAccess(user,repo.quiz(user,id).orElseThrow(QuizService::missing));
        repo.start(user,id);
        return view(repo.byQuiz(user,id).orElseThrow());
    }

    Attempt attempt(FirebaseIdentity who, UUID id) {
        UUID user=users.active(who).id();
        var attempt=repo.attempt(user,id,false).orElseThrow(QuizService::missing);
        requireAccess(user,attempt.quiz());
        return view(attempt);
    }

    @Transactional
    Attempt submit(FirebaseIdentity who, UUID id, Submission submission) {
        UUID user = users.active(who).id();
        var state = repo.attempt(user,id,true).orElseThrow(QuizService::missing);
        requireAccess(user,state.quiz());
        var answers = submission.answers().entrySet().stream().collect(Collectors.toMap(
                Map.Entry::getKey,entry -> WordSuggestion.text(entry.getValue(),250,true)));
        if (state.submitted() != null) {
            if (state.answers().equals(answers)) return view(state);
            throw new ApiFailure(HttpStatus.CONFLICT,"QUIZ_ALREADY_SUBMITTED","Bài kiểm tra đã được nộp.");
        }
        var questions = state.quiz().questions();
        if (!answers.keySet().equals(questions.stream().map(item -> item.question().id()).collect(Collectors.toSet()))) {
            throw new ApiFailure(HttpStatus.UNPROCESSABLE_ENTITY,"QUIZ_INCOMPLETE","Hãy trả lời đủ câu hỏi của bài.");
        }
        var items = questions.stream().map(item -> grade(item,answers.get(item.question().id()))).toList();
        var weak = items.stream().filter(item -> !item.correct()).map(ItemResult::korean).distinct().toList();
        repo.submit(user,id,answers,new Report((int) items.stream().filter(ItemResult::correct).count(),items.size(),items,weak));
        return view(repo.attempt(user,id,false).orElseThrow());
    }

    List<History> history(FirebaseIdentity who) { return repo.history(users.active(who).id()); }
    Page<Mistake> mistakes(FirebaseIdentity who,int page,int size) { return repo.mistakes(users.active(who).id(),page,size); }

    private List<Entry> pool(UUID user, LocalDate start, ZoneId zone) {
        var unique = new LinkedHashMap<String,Entry>();
        for (var entry : reviews.learned(user,start.atStartOfDay(zone).toInstant(),start.plusWeeks(1).atStartOfDay(zone).toInstant())) {
            if (WordSuggestion.hasHangul(entry.korean()) && !entry.korean().isBlank() && !entry.vietnamese().isBlank()) {
                unique.putIfAbsent(comparable(entry.korean()),entry);
            }
        }
        return List.copyOf(unique.values());
    }

    private static List<Snapshot> snapshot(List<Entry> pool) {
        var result = new ArrayList<Snapshot>();
        for (int i=0; i<Math.min(pool.size(),MAX_QUESTIONS); i++) {
            Entry entry = pool.get(i);
            boolean reverse = i % 2 == 1;
            String prompt = reverse ? entry.vietnamese() : entry.korean();
            String expected = reverse ? entry.korean() : entry.vietnamese();
            String explanation = entry.korean() + " nghĩa là " + entry.vietnamese() + ".";
            var distractors = new LinkedHashSet<String>();
            var paidDecks = new LinkedHashSet<UUID>();
            if (entry.paidDeck()!=null) paidDecks.add(entry.paidDeck());
            for (int shift=1; shift<pool.size() && distractors.size()<3; shift++) {
                Entry other = pool.get((i+shift)%pool.size());
                String display = reverse ? other.korean() : other.vietnamese();
                if (!comparable(display).equals(comparable(expected)) && distractors.add(display) && other.paidDeck()!=null) {
                    paidDecks.add(other.paidDeck());
                }
            }
            UUID id = UUID.randomUUID();
            if (distractors.size() < 3 || i % 5 == 4) {
                // Prefer answering in Korean for short pools or when practising recall.
                result.add(new Snapshot(new Question(id,QuestionType.FILL,entry.vietnamese(),List.of()),null,
                        entry.korean(),entry.korean(),explanation,entry.paidDeck()==null ? List.of() : List.of(entry.paidDeck())));
            } else {
                UUID correct = UUID.randomUUID();
                var options = new ArrayList<Option>();
                options.add(new Option(correct,expected));
                distractors.forEach(other -> options.add(new Option(UUID.randomUUID(),other)));
                Collections.shuffle(options);
                result.add(new Snapshot(new Question(id,QuestionType.CHOICE,prompt,List.copyOf(options)),correct,
                        expected,entry.korean(),explanation,List.copyOf(paidDecks)));
            }
        }
        return List.copyOf(result);
    }

    private static ItemResult grade(Snapshot item, String answer) {
        var question = item.question();
        boolean correct;
        String shown;
        if (question.type() == QuestionType.CHOICE) {
            var choice = question.options().stream().filter(option -> option.id().toString().equals(answer)).findFirst()
                    .orElseThrow(() -> new ApiFailure(HttpStatus.UNPROCESSABLE_ENTITY,"QUIZ_INVALID_ANSWER","Lựa chọn không có trong câu hỏi."));
            shown = choice.text();
            correct = choice.id().equals(item.correctOption());
        } else {
            shown = answer;
            correct = comparable(answer).equals(comparable(item.expected()));
        }
        return new ItemResult(question.id(),question.prompt(),shown,item.expected(),item.korean(),correct,item.explanation());
    }

    private Weekly summary(UUID user, QuizRepository.Quiz row) {
        int size = row.questions().size();
        if (!hasAccess(user,row)) return new Weekly(row.id(),row.start(),row.timezone(),Availability.ACCESS_CHANGED,size,size,null,null);
        var attempt = repo.byQuiz(user,row.id()).orElse(null);
        return new Weekly(row.id(),row.start(),row.timezone(),availability(size),size,size,
                attempt == null ? null : attempt.id(),attempt == null ? null : attempt.submitted());
    }

    private boolean hasAccess(UUID user, QuizRepository.Quiz quiz) {
        return quiz.questions().stream().map(Snapshot::paidDecks).filter(java.util.Objects::nonNull).flatMap(List::stream)
                .distinct().allMatch(deck -> decks.canStudy(user,deck));
    }

    private void requireAccess(UUID user, QuizRepository.Quiz quiz) {
        if (!hasAccess(user,quiz)) {
            throw new ApiFailure(HttpStatus.FORBIDDEN,"QUIZ_DECK_ACCESS","Bài kiểm tra chứa thẻ từ bộ bạn chưa có quyền học.");
        }
    }

    private static Availability availability(int count) {
        if (count < MIN_POOL) return Availability.NOT_ENOUGH;
        return count < FULL_POOL ? Availability.MINI : Availability.READY;
    }

    private static Attempt view(QuizRepository.Result state) {
        return new Attempt(state.id(),state.quiz().id(),state.quiz().start(),
                state.quiz().questions().stream().map(Snapshot::question).toList(),state.submitted(),state.report());
    }

    private static String comparable(String text) {
        return WordSuggestion.normalize(text).replaceAll("[\\p{P}\\p{Z}\\s]+","").strip().toLowerCase(java.util.Locale.ROOT);
    }

    private static ApiFailure missing() {
        return new ApiFailure(HttpStatus.NOT_FOUND,"QUIZ_NOT_FOUND","Không tìm thấy bài kiểm tra.");
    }
}
