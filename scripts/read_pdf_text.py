import os
import glob

def extract_pdf():
    candidates = glob.glob(r"C:\Users\kzari\OneDrive\Desktop\*ZARI*.pdf") + glob.glob(r"f:\UNI Semester\FYP IDEA\Code\code\doc\*ZARI*.pdf")
    print("Candidates:", candidates)
    if not candidates:
        print("No PDF found")
        return
        
    pdf_path = candidates[0]
    print(f"Reading PDF: {pdf_path}")
    
    text = ""
    try:
        import pypdf
        reader = pypdf.PdfReader(pdf_path)
        print(f"Total pages: {len(reader.pages)}")
        for idx, page in enumerate(reader.pages):
            page_text = page.extract_text() or ""
            text += f"\n--- PAGE {idx + 1} ---\n" + page_text
    except Exception as e:
        print("pypdf error:", e)
        try:
            import fitz
            doc = fitz.open(pdf_path)
            print(f"Total pages (PyMuPDF): {len(doc)}")
            for idx, page in enumerate(doc):
                text += f"\n--- PAGE {idx + 1} ---\n" + page.get_text()
        except Exception as e2:
            print("PyMuPDF error:", e2)
            try:
                import pypdfium2 as pdfium
                pdf = pdfium.PdfDocument(pdf_path)
                print(f"Total pages (pdfium): {len(pdf)}")
                for idx, page in enumerate(pdf):
                    text_page = page.get_textpage()
                    text += f"\n--- PAGE {idx + 1} ---\n" + text_page.get_text_range()
            except Exception as e3:
                print("pdfium error:", e3)

    if text:
        out_path = r"f:\UNI Semester\FYP IDEA\Code\code\doc\extracted_pdf_content.md"
        with open(out_path, "w", encoding="utf-8") as f:
            f.write(text)
        print(f"Extraction complete! Saved {len(text)} chars to {out_path}")
        
        # Check what chapters exist
        for line in text.splitlines():
            if "chapter" in line.lower() or "module" in line.lower() or "implementation" in line.lower():
                if len(line.strip()) < 80:
                    print("Heading:", line.strip())

if __name__ == "__main__":
    extract_pdf()
