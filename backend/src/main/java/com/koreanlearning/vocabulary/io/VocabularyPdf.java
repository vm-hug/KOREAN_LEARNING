package com.koreanlearning.vocabulary.io;

import com.koreanlearning.common.ApiFailure;
import com.koreanlearning.deck.DeckService.ExportDeck;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import org.apache.pdfbox.pdmodel.PDDocument;
import org.apache.pdfbox.pdmodel.PDPage;
import org.apache.pdfbox.pdmodel.PDPageContentStream;
import org.apache.pdfbox.pdmodel.common.PDRectangle;
import org.apache.pdfbox.pdmodel.font.PDType0Font;
import org.springframework.core.io.ClassPathResource;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Component;

@Component
class VocabularyPdf {
    private static final float MARGIN=38;
    private static final float WIDTH=(PDRectangle.A4.getWidth()-2*MARGIN-24)/2;
    private static final float FONT_SIZE=11;
    private static final float LINE_HEIGHT=17;

    byte[] export(ExportDeck deck) {
        try (var document=new PDDocument();
             var fontFile=new ClassPathResource("phase4/HocHanHangul-Regular.ttf").getInputStream();
             var output=new ByteArrayOutputStream()) {
            var font=PDType0Font.load(document,fontFile);
            var glyphs=new HashMap<Integer,String>();
            var rows=new ArrayList<List<List<String>>>();
            for (var card:deck.cards()) {
                rows.add(List.of(wrap(font,printable(font,card.front(),glyphs),WIDTH,FONT_SIZE),
                                 wrap(font,printable(font,card.back(),glyphs),WIDTH,FONT_SIZE)));
            }
            int index=0;
            while (index<rows.size()) {
                var page=new PDPage(PDRectangle.A4);
                document.addPage(page);
                try (var stream=new PDPageContentStream(document,page)) {
                    float y=PDRectangle.A4.getHeight()-MARGIN;
                    for (String line:wrap(font,printable(font,deck.title(),glyphs),WIDTH*2,17)) {
                        text(stream,font,line,MARGIN,y,17);
                        y-=23;
                    }
                    text(stream,font,"Mặt trước",MARGIN,y-8,FONT_SIZE);
                    text(stream,font,"Mặt sau",MARGIN+WIDTH+24,y-8,FONT_SIZE);
                    y-=26;
                    while (index<rows.size()) {
                        var row=rows.get(index);
                        float height=Math.max(row.get(0).size(),row.get(1).size())*LINE_HEIGHT+14;
                        if (y-height<MARGIN) break;
                        for (int col=0;col<2;col++) {
                            for (int line=0;line<row.get(col).size();line++) {
                                text(stream,font,row.get(col).get(line),MARGIN+col*(WIDTH+24),y-line*LINE_HEIGHT,FONT_SIZE);
                            }
                        }
                        stream.setStrokingColor(.8f,.8f,.8f);
                        stream.moveTo(MARGIN,y-height+LINE_HEIGHT);
                        stream.lineTo(PDRectangle.A4.getWidth()-MARGIN,y-height+LINE_HEIGHT);
                        stream.stroke();
                        y-=height;
                        index++;
                    }
                }
            }
            document.save(output);
            return output.toByteArray();
        } catch (IOException error) {
            throw new ApiFailure(HttpStatus.SERVICE_UNAVAILABLE,"VOCABULARY_PDF_UNAVAILABLE","Chưa tạo được PDF từ vựng.");
        }
    }

    private static List<String> wrap(PDType0Font font,String value,float width,float size) throws IOException {
        var lines=new ArrayList<String>();
        var line=new StringBuilder();
        float used=0;
        for (int offset=0;offset<value.length();) {
            int point=value.codePointAt(offset);
            String glyph=Character.toString(point);
            offset+=Character.charCount(point);
            if (point=='\n') {
                lines.add(line.toString().stripTrailing());
                line.setLength(0);
                used=0;
                continue;
            }
            float advance=font.getStringWidth(glyph)*size/1000;
            if (used+advance>width && !line.isEmpty()) {
                lines.add(line.toString().stripTrailing());
                line.setLength(0);
                used=0;
            }
            if (!line.isEmpty() || !Character.isWhitespace(point)) {
                line.append(glyph);
                used+=advance;
            }
        }
        if (!line.isEmpty() || lines.isEmpty()) lines.add(line.toString().stripTrailing());
        return lines;
    }

    private static String printable(PDType0Font font,String input,Map<Integer,String> cache) throws IOException {
        var value=new StringBuilder();
        for (int point:input.replaceAll("\\s+", " ").codePoints().toArray()) {
            if (Character.isISOControl(point)) point=' ';
            String encoded=cache.get(point);
            if (encoded==null) {
                encoded=Character.toString(point);
                try { font.getStringWidth(encoded); }
                catch (IllegalArgumentException error) { encoded="?"; }
                cache.put(point,encoded);
            }
            value.append(encoded);
        }
        return value.toString();
    }

    private static void text(PDPageContentStream stream,PDType0Font font,String text,float x,float y,float size)
            throws IOException {
        stream.beginText();
        stream.setFont(font,size);
        stream.newLineAtOffset(x,y);
        stream.showText(text);
        stream.endText();
    }
}
