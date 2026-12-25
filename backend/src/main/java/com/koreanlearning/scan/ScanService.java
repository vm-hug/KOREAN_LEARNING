package com.koreanlearning.scan;

import static com.koreanlearning.scan.ScanDtos.*;

import com.koreanlearning.ai.AiService;
import com.koreanlearning.common.ApiFailure;
import com.koreanlearning.common.Page;
import com.koreanlearning.learning.LearningImportService;
import com.koreanlearning.learning.WordSuggestion;
import com.koreanlearning.media.ImageValidation;
import com.koreanlearning.security.FirebaseIdentity;
import com.koreanlearning.user.UserAccount;
import com.koreanlearning.user.UserService;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.List;
import java.util.Objects;
import java.util.UUID;
import java.util.concurrent.RejectedExecutionException;
import javax.imageio.ImageIO;
import org.springframework.beans.factory.annotation.Qualifier;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.core.task.TaskExecutor;
import org.springframework.http.HttpStatus;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.support.TransactionTemplate;
import org.springframework.web.multipart.MultipartFile;

@Service
class ScanService {
    private static final int MAX_CANDIDATES = 40;

    private final ScanRepository repo;
    private final AiService ai;
    private final UserService users;
    private final LearningImportService imports;
    private final TransactionTemplate transactions;
    private final TaskExecutor executor;
    private final Clock clock;
    private final int retentionDays;

    ScanService(ScanRepository repo, AiService ai, UserService users, LearningImportService imports,
                TransactionTemplate transactions, @Qualifier("scanExecutor") TaskExecutor executor, Clock clock,
                @Value("${app.phase3.scan-retention-days:30}") int retentionDays) {
        this.repo=repo;
        this.ai=ai;
        this.users=users;
        this.imports=imports;
        this.transactions=transactions;
        this.executor=executor;
        this.clock=clock;
        this.retentionDays=Math.clamp(retentionDays,1,90);
    }

    @Transactional
    Document create(FirebaseIdentity who, Create input) {
        UUID owner=users.active(who).id();
        String text=WordSuggestion.text(input.text(),6000,true);
        UUID id=repo.create(owner,input.onDevice() ? Source.DEVICE : Source.TEXT,text,input.history(),retention(input.history()));
        return document(owner,id);
    }

    Document image(FirebaseIdentity who, MultipartFile file, boolean history, boolean consent) {
        UUID owner=users.active(who).id();
        ai.requireConsent(consent);
        String format=ImageValidation.format(file);
        try {
            byte[] bytes=ai.external() ? withoutMetadata(file,format) : file.getBytes();
            return image(owner,Source.IMAGE,bytes,format.equals("png") ? "image/png" : "image/jpeg",history,consent);
        } catch (IOException error) {
            throw invalid("Không đọc được ảnh đã chọn.");
        }
    }

    private byte[] withoutMetadata(MultipartFile file, String format) throws IOException {
        try (var original=file.getInputStream(); var clean=new ByteArrayOutputStream()) {
            // Pass pixels to a fresh encoder. Source metadata and trailing bytes are excluded.
            var pixels=ImageIO.read(original);
            if (pixels==null || !ImageIO.write(pixels,format,clean) || clean.size()>10*1024*1024) {
                throw invalid("Cắt nhỏ ảnh trước khi gửi để nhận diện.");
            }
            return clean.toByteArray();
        }
    }

    Document demo(FirebaseIdentity who, boolean history) {
        UUID owner=users.active(who).id();
        if (!"demo".equals(ai.usage(owner).provider())) throw missing();
        return image(owner,Source.DEMO,ai.sampleImage(),"image/png",history,false);
    }

    private Document image(UUID owner, Source source, byte[] bytes, String mime, boolean history, boolean consent) {
        UUID job=UUID.randomUUID();
        UUID id=Objects.requireNonNull(transactions.execute(tx -> {
            var document=repo.create(owner,source,"",history,retention(history));
            repo.start(document,job,Job.OCR);
            return document;
        }));
        submit(id,job,() -> repo.finishOcr(id,job,ai.readImage(owner,job,bytes,mime,consent)));
        return document(owner,id);
    }

    @Transactional(readOnly = true)
    Document get(FirebaseIdentity who, UUID id) {
        return document(users.active(who).id(),id);
    }

    Page<History> history(FirebaseIdentity who, int page, int size) {
        return repo.history(users.active(who).id(),clock.instant(),page,size);
    }

    @Transactional
    Document edit(FirebaseIdentity who, UUID id, Edit input) {
        UUID owner=users.active(who).id();
        var row=locked(owner,id,input.revision());
        String text=WordSuggestion.text(input.text(),6000,false);
        if (!text.equals(row.text())) repo.edit(id,text);
        return document(owner,id);
    }

    Document analyze(FirebaseIdentity who, UUID id, Analyze input) {
        var actor=users.active(who);
        UUID owner=actor.id();
        UUID job=UUID.randomUUID();
        String text=transactions.execute(tx -> {
            var row=locked(owner,id,input.revision());
            if (row.status()==Status.PROCESSING || repo.result(id,row.revision()).isPresent()) return null;
            if (!WordSuggestion.hasHangul(row.text())) throw invalid("Thêm chữ Hangul trước khi dịch.");
            ai.requireConsent(input.consent());
            repo.start(id,job,Job.ANALYZE);
            return row.text();
        });
        if (text != null) {
            submit(id,job,() -> {
                var analysis=ai.analyze(owner,job,text,level(actor),input.consent());
                transactions.executeWithoutResult(tx -> {
                    if (repo.finishAnalysis(id,job)) repo.saveAnalysis(id,input.revision(),analysis);
                });
            });
        }
        return document(owner,id);
    }

    Candidate select(FirebaseIdentity who, UUID id, Selection input) {
        var actor=users.active(who);
        var row=find(actor.id(),id,false);
        version(row,input.revision());
        var result=requireResult(row);
        var existing=result.candidates().stream().filter(c -> c.startOffset()==input.startOffset()
                && c.endOffset()==input.endOffset()).findFirst();
        if (existing.isPresent()) return existing.get();
        String surface = selectedText(row.text(), input);
        WordSuggestion word=ai.selection(actor.id(),UUID.randomUUID(),row.text(),surface,level(actor),input.consent());
        return transactions.execute(tx -> {
            var current=requireResult(locked(actor.id(),id,input.revision()));
            if (current.candidates().size()>=MAX_CANDIDATES) throw invalid("Mỗi bản quét có tối đa 40 cụm từ.");
            return repo.add(current.id(),word,input.startOffset(),input.endOffset());
        });
    }

    SelectionResult selectTerms(FirebaseIdentity who, UUID id, Selection input) {
        var actor = users.active(who);
        var row = find(actor.id(), id, false);
        version(row, input.revision());
        var result = requireResult(row);
        String surface = selectedText(row.text(), input);
        if (result.candidates().size() >= MAX_CANDIDATES) {
            var existing = candidatesInSelection(result, input);
            if (existing.isEmpty()) throw invalid("Mỗi bản quét có tối đa 40 cụm từ.");
            return new SelectionResult(existing);
        }
        var tokens = ai.selectionTerms(actor.id(), UUID.randomUUID(), row.text(), surface, level(actor),
                input.consent());
        return transactions.execute(tx -> {
            var current = requireResult(locked(actor.id(), id, input.revision()));
            int remaining = MAX_CANDIDATES - current.candidates().size();
            for (var token : tokens) {
                if (remaining == 0) break;
                int start = input.startOffset() + token.startOffset();
                int end = input.startOffset() + token.endOffset();
                boolean exists = current.candidates().stream()
                        .anyMatch(candidate -> candidate.startOffset() == start && candidate.endOffset() == end);
                if (!exists) {
                    repo.add(current.id(), token.word(), start, end);
                    remaining--;
                }
            }
            var updated = repo.result(id, input.revision()).orElseThrow(ScanService::missing);
            return new SelectionResult(candidatesInSelection(updated, input));
        });
    }

    private static List<Candidate> candidatesInSelection(Result result, Selection input) {
        return result.candidates().stream()
                .filter(candidate -> candidate.startOffset() >= input.startOffset()
                        && candidate.endOffset() <= input.endOffset())
                .toList();
    }

    private static String selectedText(String text, Selection input) {
        int start = input.startOffset(), end = input.endOffset();
        if (start < 0 || start >= end || end > text.length() || end - start > 100) {
            throw invalid("Vùng chọn không hợp lệ.");
        }
        String surface = text.substring(start, end);
        if (!surface.equals(surface.strip()) || !WordSuggestion.hasHangul(surface)
                || !AiService.validSpan(text, start, end, surface)) {
            throw invalid("Cần bôi đen chữ Hàn, không kèm khoảng trắng ở đầu hoặc cuối.");
        }
        return surface;
    }

    @Transactional
    Candidate editCandidate(FirebaseIdentity who, UUID id, UUID candidate, CandidateEdit input) {
        var result=requireResult(locked(users.active(who).id(),id,input.revision()));
        var existing=requireCandidate(result,candidate);
        var word=input.word().checked();
        if (!word.surface().equals(existing.word().surface())) throw invalid("Mặt chữ phải khớp vùng đã chọn.");
        return repo.update(candidate,word);
    }

    @Transactional
    LearningImportService.Result save(FirebaseIdentity who, UUID id, Save input) {
        var result=requireResult(locked(users.active(who).id(),id,input.revision()));
        var words=input.candidateIds().stream().distinct().map(candidate -> requireCandidate(result,candidate).word()).toList();
        return imports.saveWithRomanization(who,id,input.requestId(),input,words,input.target());
    }

    @Transactional
    void delete(FirebaseIdentity who, UUID id) {
        var row=find(users.active(who).id(),id,true);
        repo.delete(row.id());
    }

    @Scheduled(fixedDelayString="${app.phase3.cleanup-ms:60000}")
    void prune() {
        Instant now=clock.instant();
        repo.expire(now,now.minus(Duration.ofMinutes(4)));
    }

    private void submit(UUID id, UUID job, Runnable work) {
        try {
            executor.execute(() -> {
                try {
                    work.run();
                } catch (RuntimeException error) {
                    repo.fail(id,job,error instanceof ApiFailure known ? known.code() : "SCAN_FAILED");
                }
            });
        } catch (RejectedExecutionException error) {
            repo.fail(id,job,"SCAN_BUSY");
        }
    }

    private Document document(UUID owner, UUID id) {
        var row=find(owner,id,false);
        return new Document(id,row.source(),row.originalText(),row.text(),row.revision(),row.status(),row.jobId(),row.job(),
                row.errorCode(),row.history(),row.retentionAt(),repo.result(id,row.revision()).orElse(null));
    }

    private Document find(UUID owner, UUID id, boolean lock) {
        return repo.find(owner,id,clock.instant(),lock).orElseThrow(ScanService::missing);
    }

    private Document locked(UUID owner, UUID id, int revision) {
        var row=find(owner,id,true);
        version(row,revision);
        return row;
    }

    private void version(Document row, int expected) {
        if (row.revision()!=expected) throw new ApiFailure(HttpStatus.CONFLICT,"SCAN_CHANGED",
                "Văn bản đã đổi. Tải lại bản quét trước khi chọn hoặc lưu từ.");
    }

    private Result requireResult(Document row) {
        return repo.result(row.id(),row.revision()).orElseThrow(() -> invalid("Hãy dịch và phân tích bản văn hiện tại."));
    }

    private Candidate requireCandidate(Result result, UUID candidate) {
        return result.candidates().stream().filter(item -> item.id().equals(candidate)).findFirst().orElseThrow(ScanService::missing);
    }

    private Instant retention(boolean history) { return clock.instant().plus(Duration.ofDays(history ? retentionDays : 1)); }

    private String level(UserAccount actor) { return actor.level()==null ? "BEGINNER" : actor.level().name(); }

    private static ApiFailure missing() {
        return new ApiFailure(HttpStatus.NOT_FOUND,"SCAN_NOT_FOUND","Bản quét này không còn khả dụng.");
    }

    private static ApiFailure invalid(String message) {
        return new ApiFailure(HttpStatus.UNPROCESSABLE_ENTITY,"INVALID_SCAN",message);
    }
}
