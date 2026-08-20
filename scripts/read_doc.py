import os
import zipfile
import xml.etree.ElementTree as ET
import glob

def extract_docx(file_path):
    print(f"Reading DOCX: {file_path}")
    with zipfile.ZipFile(file_path) as docx:
        tree = ET.fromstring(docx.read('word/document.xml'))
        namespaces = {'w': 'http://schemas.openxmlformats.org/wordprocessingml/2006/main'}
        
        paragraphs = []
        for p in tree.iterfind('.//w:p', namespaces):
            # Check for heading style if any
            pStyle = p.find('.//w:pPr/w:pStyle', namespaces)
            style_val = pStyle.attrib.get('{http://schemas.openxmlformats.org/wordprocessingml/2006/main}val', '') if pStyle is not None else ''
            
            texts = [node.text for node in p.iterfind('.//w:t', namespaces) if node.text]
            if texts:
                p_text = ''.join(texts).strip()
                if p_text:
                    if 'Heading1' in style_val or 'Heading 1' in style_val:
                        paragraphs.append(f"\n# {p_text}\n")
                    elif 'Heading2' in style_val or 'Heading 2' in style_val:
                        paragraphs.append(f"\n## {p_text}\n")
                    elif 'Heading3' in style_val or 'Heading 3' in style_val:
                        paragraphs.append(f"\n### {p_text}\n")
                    else:
                        paragraphs.append(p_text)
                        
        # Check tables
        tables = []
        for t in tree.iterfind('.//w:tbl', namespaces):
            table_rows = []
            for r in t.iterfind('.//w:tr', namespaces):
                row_cells = []
                for c in r.iterfind('.//w:tc', namespaces):
                    c_texts = [node.text for node in c.iterfind('.//w:t', namespaces) if node.text]
                    row_cells.append(' '.join(c_texts).strip())
                if any(row_cells):
                    table_rows.append(" | ".join(row_cells))
            if table_rows:
                tables.append("\n[TABLE]\n" + "\n".join(table_rows) + "\n[/TABLE]\n")
                
        return '\n\n'.join(paragraphs), tables

def main():
    desktop = r"C:\Users\kzari\OneDrive\Desktop"
    docx_candidates = glob.glob(os.path.join(desktop, "*ZARI*.docx")) + glob.glob(os.path.join(desktop, "*ZARI*.pdf"))
    print("Found candidates on Desktop:", docx_candidates)
    
    target_docx = r"C:\Users\kzari\OneDrive\Desktop\ZARI Zero-Latency-Application-Resource-Intelligence.docx"
    if not os.path.exists(target_docx) and docx_candidates:
        target_docx = docx_candidates[0]
        
    if os.path.exists(target_docx) and target_docx.endswith('.docx'):
        text, tables = extract_docx(target_docx)
        out_path = r"f:\UNI Semester\FYP IDEA\Code\code\doc\extracted_document_content.md"
        os.makedirs(os.path.dirname(out_path), exist_ok=True)
        with open(out_path, 'w', encoding='utf-8') as f:
            f.write(f"# Extracted Content from {target_docx}\n\n")
            f.write(text)
            if tables:
                f.write("\n\n# EXTRACTED TABLES\n\n")
                for tbl in tables:
                    f.write(tbl + "\n")
        print(f"Extraction successful! Written {len(text)} chars to {out_path}")
    else:
        print("Target DOCX not found, looking in doc directory...")
        doc_dir_candidates = glob.glob(r"f:\UNI Semester\FYP IDEA\Code\code\doc\*ZARI*")
        print("In doc dir:", doc_dir_candidates)

if __name__ == '__main__':
    main()
