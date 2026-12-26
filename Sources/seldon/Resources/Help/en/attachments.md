# Images and Files

## Chat attachments

Click + → Add Images, PDFs or Text… or drag files into chat. Press ⌘V in the message field to paste screenshots or files copied in Finder. Plain text goes at the cursor. Choose + → Paste as Attachment to add it as a document.

Click a card to preview or × to remove it. Ask a question or send the files alone for a summary. Attach up to four files per message, each up to 16 MB and 60,000 extracted characters. The model context may fit less. Split long documents or start a new chat.

## Image understanding

On macOS 27 or later with a vision-capable on-device model, Image understanding sends the actual picture to the local model. The longest side is limited to 2,048 pixels, preserving proportions. Only the first frame is used. Try asking “What color is the shape on the left?” Verify fine details and complex charts.

## Text recognition (OCR)

Click an image to review text recognized locally by Apple Vision. Choose OCR only to give the model just the text. It cannot see objects or colors in this mode. Without model vision support, only OCR is available. An image with no recognized text requires image understanding. Check handwriting, equations and blurry text carefully.

## Import a document

PDFs can have up to 40 pages. Axiligence reads each page’s text layer and runs Apple Vision on pages without text. The card reports skipped pages with no readable text. For visual questions, attach a screenshot separately.

Import text from TXT, Markdown, CSV, JSON or RTF. UTF-8 is recommended. Pasting a path alone does not read a file. Writing workspaces still have their own Import button.

Chats with files require On Device and disable tools. With history enabled, nontemporary chats retain names, extracted text and compressed images used for image understanding. JSON exports include this data. Markdown and TXT include names and extracted text.
