import XCTest
@testable import PapoCore

final class WhatsAppParserTests: XCTestCase {
    func testIOSExportWithMultilineMessagesAndNoise() {
        let chat = """
        [29/11/2026, 14:30:01] Maria: \u{200E}Messages and calls are end-to-end encrypted.
        [29/11/2026, 14:32:10] Maria: Oi, tudo bem?
        Vamos à praia amanhã?
        [29/11/2026, 14:33:00] Vince: Sim! Que horas?
        [29/11/2026, 14:33:30] Maria: \u{200E}image omitted
        [29/11/2026, 14:34:00] Maria: Às 10h 😊 https://maps.example.com/x
        """
        let messages = WhatsAppParser.parse(chat)
        XCTAssertEqual(messages.map(\.sender), ["Maria", "Vince", "Maria"])
        XCTAssertEqual(messages[0].text, "Oi, tudo bem?\nVamos à praia amanhã?")
        XCTAssertEqual(messages[2].text, "Às 10h 😊")
        XCTAssertEqual(WhatsAppParser.senders(in: messages).first?.name, "Maria")
    }

    func testCopiedMessagesTimeFirstBracket() {
        let chat = "[14:32, 29/11/2026] João Silva: Beleza, valeu!\n[14:35, 29/11/2026] Eu: De nada"
        let messages = WhatsAppParser.parse(chat)
        XCTAssertEqual(messages.count, 2)
        XCTAssertEqual(messages[0].sender, "João Silva")
        XCTAssertEqual(messages[0].text, "Beleza, valeu!")
    }

    func testAndroidExportFormats() {
        let chat = """
        29/11/2026 14:32 - As mensagens e as chamadas são protegidas com a criptografia de ponta a ponta.
        29/11/2026 14:32 - Ana: Bom dia!
        11/29/26, 2:33\u{202F}PM - Ana: Você vem hoje?
        11/29/26, 2:34 PM - Ana: <Media omitted>
        """
        let messages = WhatsAppParser.parse(chat)
        XCTAssertEqual(messages.map(\.text), ["Bom dia!", "Você vem hoje?"])
        XCTAssertEqual(messages.map(\.sender), ["Ana", "Ana"])
    }

    func testPlainTextBecomesOneMessagePerLine() {
        let messages = WhatsAppParser.parse("Oi sumido!\n\nBora tomar um café amanhã?\n😂😂")
        XCTAssertEqual(messages.map(\.text), ["Oi sumido!", "Bora tomar um café amanhã?"])
        XCTAssertNil(messages[0].sender)
    }
}
