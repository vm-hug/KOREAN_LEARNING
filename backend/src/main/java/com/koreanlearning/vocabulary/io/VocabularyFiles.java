package com.koreanlearning.vocabulary.io;

import com.koreanlearning.common.ApiFailure;
import com.koreanlearning.learning.LearningImportService;
import com.koreanlearning.learning.WordSuggestion;
import com.koreanlearning.security.FirebaseIdentity;
import com.koreanlearning.user.UserService;
import jakarta.validation.Valid;
import jakarta.validation.constraints.*;
import java.io.ByteArrayInputStream;
import java.io.IOException;
import java.io.InputStreamReader;
import java.nio.charset.CodingErrorAction;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Locale;
import java.util.UUID;
import java.util.zip.ZipInputStream;
import org.apache.commons.csv.CSVFormat;
import org.apache.poi.ss.usermodel.CellType;
import org.apache.poi.ss.usermodel.DataFormatter;
import org.apache.poi.xssf.usermodel.XSSFWorkbook;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.web.multipart.MultipartFile;

@Service
class VocabularyFiles {
    private static final int MAX_ROWS=200;
    private static final int MAX_COLUMNS=24;
    private static final int MAX_BYTES=1_500_000;
    private static final int MAX_EXPANDED=12_000_000;
    private static final UUID SOURCE=UUID.fromString("67000000-0000-4000-8000-000000000001");

    enum Separator { COMMA, SEMICOLON, TAB }
    enum RowStatus { VALID, DUPLICATE, INVALID }

    record Cells(int row, List<String> cells) {}
    record Preview(List<String> sheets, int sheet, List<String> columns, List<Cells> rows) {}
    record WordRow(@Min(1) @Max(1_100_000) int row, @Size(max=512) String korean,
                   @Size(max=512) String vietnamese) {}
    record Check(@NotEmpty @Size(max=MAX_ROWS) List<@NotNull @Valid WordRow> rows) {}
    record RowResult(int row, RowStatus status, String message) {}
    record Checked(List<RowResult> rows) {}
    record Commit(@NotNull UUID requestId, @NotEmpty @Size(max=MAX_ROWS) List<@NotNull @Valid WordRow> rows,
                  @Valid LearningImportService.Target target) {}
    private record Parsed(WordSuggestion word, RowResult result) {}

    private final UserService users;
    private final LearningImportService imports;

    VocabularyFiles(UserService users, LearningImportService imports) {
        this.users=users;
        this.imports=imports;
    }

    Preview preview(FirebaseIdentity identity, MultipartFile file, boolean header, Separator separator, int sheet) {
        users.active(identity);
        if (file.isEmpty() || file.getSize()>MAX_BYTES) {
            throw invalid("Chọn tệp CSV hoặc XLSX tối đa 1,5 MB.");
        }
        String name=file.getOriginalFilename();
        if (name==null) throw invalid("Tệp cần có tên và phần mở rộng .csv hoặc .xlsx.");
        try {
            byte[] data=file.getBytes();
            if (name.toLowerCase(Locale.ROOT).endsWith(".xlsx")) return workbook(data,header,sheet);
            if (name.toLowerCase(Locale.ROOT).endsWith(".csv")) return table(csv(data,separator),header,List.of(),0);
        } catch (IOException | IllegalArgumentException error) {
            throw invalid("Không đọc được tệp. Hãy kiểm tra định dạng CSV UTF-8 hoặc Excel XLSX.");
        }
        throw invalid("Hỗ trợ CSV UTF-8 và Excel XLSX.");
    }

    Checked check(FirebaseIdentity identity, Check input) {
        users.active(identity);
        return new Checked(parse(input.rows()).stream().map(Parsed::result).toList());
    }

    LearningImportService.Result commit(FirebaseIdentity identity, Commit input) {
        var checked=parse(input.rows());
        if (checked.stream().anyMatch(row -> row.result().status()==RowStatus.INVALID)) {
            throw invalid("Còn dòng không hợp lệ. Hãy kiểm tra lại phần đối chiếu cột.");
        }
        var words=checked.stream().filter(row -> row.result().status()==RowStatus.VALID).map(Parsed::word).toList();
        return imports.save(identity,SOURCE,input.requestId(),input,words,input.target());
    }

    private static List<Parsed> parse(List<WordRow> rows) {
        var seen=new HashSet<List<String>>();
        var result=new ArrayList<Parsed>();
        for (var row:rows) {
            try {
                var word=new WordSuggestion(row.korean(),row.korean(),"OTHER",row.vietnamese(),"","").checked();
                boolean unique=seen.add(List.of(word.lemma().toLowerCase(Locale.ROOT),word.meaningVi().toLowerCase(Locale.ROOT)));
                result.add(new Parsed(word,new RowResult(row.row(),unique ? RowStatus.VALID : RowStatus.DUPLICATE,
                        unique ? null : "Trùng từ và nghĩa với dòng trước.")));
            } catch (ApiFailure failure) {
                result.add(new Parsed(null,new RowResult(row.row(),RowStatus.INVALID,failure.getMessage())));
            }
        }
        return result;
    }

    private static List<Cells> csv(byte[] bytes, Separator separator) throws IOException {
        int offset=bytes.length>=3 && bytes[0]==(byte)0xef && bytes[1]==(byte)0xbb && bytes[2]==(byte)0xbf ? 3 : 0;
        char delimiter=switch(separator) { case COMMA -> ','; case SEMICOLON -> ';'; case TAB -> '\t'; };
        var charset=StandardCharsets.UTF_8.newDecoder().onMalformedInput(CodingErrorAction.REPORT)
                .onUnmappableCharacter(CodingErrorAction.REPORT);
        var reader=new InputStreamReader(new ByteArrayInputStream(bytes,offset,bytes.length-offset),charset);
        var result=new ArrayList<Cells>();
        try (var parser=CSVFormat.RFC4180.builder().setDelimiter(delimiter).get().parse(reader)) {
            for (var record:parser) {
                result.add(new Cells(Math.toIntExact(record.getRecordNumber()),record.toList()));
                limits(result);
            }
        } catch (java.io.UncheckedIOException error) {
            throw error.getCause();
        }
        return result;
    }

    private static Preview workbook(byte[] bytes, boolean header, int sheet) throws IOException {
        checkArchive(bytes);
        try (var workbook=new XSSFWorkbook(new ByteArrayInputStream(bytes))) {
            if (sheet<0 || sheet>=workbook.getNumberOfSheets()) throw invalid("Chọn một trang tính có trong tệp.");
            var names=new ArrayList<String>();
            for (int i=0;i<workbook.getNumberOfSheets();i++) names.add(workbook.getSheetName(i));
            var formatter=new DataFormatter(Locale.ROOT);
            var result=new ArrayList<Cells>();
            for (var row:workbook.getSheetAt(sheet)) {
                int width=row.getLastCellNum();
                if (width>MAX_COLUMNS) throw invalid("Tệp có nhiều hơn 24 cột.");
                var cells=new ArrayList<String>();
                for (int col=0;col<width;col++) {
                    var cell=row.getCell(col);
                    cells.add(cell==null || cell.getCellType()==CellType.FORMULA ? "" : formatter.formatCellValue(cell));
                }
                if (cells.stream().allMatch(String::isBlank)) continue;
                result.add(new Cells(row.getRowNum()+1,cells));
                limits(result);
            }
            return table(result,header,names,sheet);
        }
    }

    private static void checkArchive(byte[] bytes) throws IOException {
        var entries=new HashSet<String>();
        int expanded=0;
        boolean hasWorkbook=false;
        try (var zip=new ZipInputStream(new ByteArrayInputStream(bytes))) {
            for (var entry=zip.getNextEntry();entry!=null;entry=zip.getNextEntry()) {
                if (!entries.add(entry.getName()) || entries.size()>256) throw invalid("Cấu trúc tệp XLSX không hợp lệ.");
                if ("xl/workbook.xml".equals(entry.getName())) hasWorkbook=true;
                var buffer=new byte[8192];
                for (int count=zip.read(buffer);count!=-1;count=zip.read(buffer)) {
                    expanded+=count;
                    if (expanded>MAX_EXPANDED) throw invalid("Nội dung giải nén của tệp XLSX vượt giới hạn.");
                }
            }
        }
        if (!hasWorkbook) throw invalid("Tệp không có bảng tính XLSX.");
    }

    private static Preview table(List<Cells> contents, boolean header, List<String> sheets, int sheet) {
        var filtered=contents.stream().filter(row -> row.cells().stream().anyMatch(cell -> !cell.isBlank())).toList();
        if (filtered.size() <= (header ? 1 : 0)) throw invalid("Tệp chưa có dòng dữ liệu.");
        var rows=filtered.subList(header ? 1 : 0,filtered.size());
        if (rows.size()>MAX_ROWS) throw invalid("Mỗi lần nhập hỗ trợ tối đa 200 dòng.");
        int width=filtered.stream().mapToInt(row -> row.cells().size()).max().orElse(0);
        var labels=new ArrayList<String>();
        for (int i=0;i<width;i++) {
            var first=filtered.getFirst().cells();
            String title=header && i<first.size() ? first.get(i).strip() : "";
            labels.add(title.isEmpty() ? "Cột "+(i+1) : title);
        }
        return new Preview(sheets,sheet,labels,rows);
    }

    private static void limits(List<Cells> rows) {
        var cells=rows.getLast().cells();
        if (rows.size()>MAX_ROWS+1 || cells.size()>MAX_COLUMNS || cells.stream().anyMatch(cell -> cell.length()>512)) {
            throw invalid("Giới hạn gồm 200 dòng dữ liệu, 24 cột và 512 ký tự mỗi ô.");
        }
    }

    private static ApiFailure invalid(String message) {
        return new ApiFailure(HttpStatus.UNPROCESSABLE_ENTITY,"VOCABULARY_FILE_INVALID",message);
    }
}
