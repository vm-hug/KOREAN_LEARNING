package com.koreanlearning.skills;

import com.koreanlearning.common.ApiFailure;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.util.List;
import org.apache.pdfbox.pdmodel.PDDocument;
import org.apache.pdfbox.pdmodel.PDPage;
import org.apache.pdfbox.pdmodel.PDPageContentStream;
import org.apache.pdfbox.pdmodel.common.PDRectangle;
import org.apache.pdfbox.pdmodel.font.PDType0Font;
import org.apache.pdfbox.pdmodel.graphics.state.RenderingMode;
import org.springframework.core.io.ClassPathResource;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Component;

@Component
class WritingWorksheet {
    private static final float MARGIN = 37;
    private static final PDRectangle A4 = PDRectangle.A4;

    byte[] render(List<String> texts, int repetitions, int cellMm) {
        if (texts.isEmpty()) throw SkillService.invalid("Bộ thẻ chưa có chữ Hàn để tạo phiếu luyện viết.");
        if (texts.stream().mapToInt(String::length).sum() > 160) {
            throw SkillService.invalid("Hãy chọn từng từ để xuất phiếu cho bộ dài.");
        }
        float cell = cellMm * 72f / 25.4f;
        int columns = (int) ((A4.getWidth() - 2 * MARGIN) / cell);
        try (var document = new PDDocument(); var fontInput = new ClassPathResource("phase4/HocHanHangul-Regular.ttf").getInputStream();
             var output = new ByteArrayOutputStream()) {
            var font = PDType0Font.load(document,fontInput);
            PDPageContentStream stream = null;
            float y = 0;
            try {
                for (String item : texts) {
                    int[] letters = item.codePoints()
                            .filter(code -> Character.UnicodeScript.of(code) == Character.UnicodeScript.HANGUL).toArray();
                    for (int letter : letters) {
                        if (y < MARGIN + cell) {
                            if (stream != null) stream.close();
                            var page = new PDPage(A4);
                            document.addPage(page);
                            stream = new PDPageContentStream(document,page);
                            write(stream,font,"Phiếu luyện viết Hangul",18,MARGIN,A4.getHeight()-MARGIN,false);
                            write(stream,font,"Tô theo mẫu rồi tự viết vào các ô trống.",10,MARGIN,A4.getHeight()-MARGIN-22,false);
                            y = A4.getHeight() - MARGIN - 38;
                        }
                        String glyph = new String(Character.toChars(letter));
                        int boxes = repetitions + 2;
                        for (int first=0; first<boxes; first+=columns) {
                            if (y < MARGIN + cell) {
                                stream.close();
                                var page = new PDPage(A4);
                                document.addPage(page);
                                stream = new PDPageContentStream(document,page);
                                y = A4.getHeight() - MARGIN;
                            }
                            int count = Math.min(columns,boxes-first);
                            for (int col=0; col<count; col++) {
                                float x = MARGIN + col*cell;
                                box(stream,x,y-cell,cell);
                                if (first+col < 2) {
                                    float fontSize = cell*.68f;
                                    float width = font.getStringWidth(glyph)*fontSize/1000f;
                                    write(stream,font,glyph,fontSize,x+(cell-width)/2,y-cell*.77f,first+col==1);
                                }
                            }
                            y -= cell + 7;
                        }
                    }
                    y -= 10;
                }
            } finally {
                if (stream != null) stream.close();
            }
            document.save(output);
            return output.toByteArray();
        } catch (IllegalArgumentException error) {
            throw SkillService.invalid("Font của phiếu chưa hỗ trợ một ký tự Hangul trong văn bản.");
        } catch (IOException error) {
            throw new ApiFailure(HttpStatus.SERVICE_UNAVAILABLE,"WORKSHEET_UNAVAILABLE","Chưa tạo được phiếu luyện viết PDF.");
        }
    }

    private static void box(PDPageContentStream stream, float x, float y, float cell) throws IOException {
        stream.setStrokingColor(.68f,.73f,.77f);
        stream.setLineWidth(.55f);
        stream.addRect(x,y,cell,cell);
        stream.stroke();
        stream.setLineDashPattern(new float[]{1.5f,2},0);
        stream.moveTo(x+cell/2,y);
        stream.lineTo(x+cell/2,y+cell);
        stream.moveTo(x,y+cell/2);
        stream.lineTo(x+cell,y+cell/2);
        stream.stroke();
        stream.setLineDashPattern(new float[]{},0);
    }

    private static void write(PDPageContentStream stream, PDType0Font font, String text, float size,
                              float x, float y, boolean outline) throws IOException {
        stream.saveGraphicsState();
        if (outline) {
            stream.setStrokingColor(.36f,.45f,.51f);
            stream.setLineWidth(.75f);
            stream.setLineDashPattern(new float[]{1,1.5f},0);
        }
        stream.beginText();
        stream.setFont(font,size);
        stream.setRenderingMode(outline ? RenderingMode.STROKE : RenderingMode.FILL);
        stream.newLineAtOffset(x,y);
        stream.showText(text);
        stream.endText();
        stream.restoreGraphicsState();
    }
}
