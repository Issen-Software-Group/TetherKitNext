// Firma un DMG para el actualizador y escribe la firma en la salida. Usa solo lo que trae macOS.
//   SPARKLE_ED_PRIVATE_KEY=… swift scripts/firmar-actualizacion.swift MiApp.app MiApp.dmg
// La clave es una semilla Ed25519 de 32 bytes en base64. Se comprueba contra la pública que lleva la app: si no
// fueran pareja, todos los Mac rechazarían la actualización.
import CryptoKit
import Foundation

func fail(_ text: String) -> Never {
    FileHandle.standardError.write(Data("ERROR: \(text)\n".utf8))
    exit(1)
}

guard CommandLine.arguments.count == 3 else { fail("Uso: firmar-actualizacion.swift MiApp.app MiApp.dmg") }
let (app, dmg) = (CommandLine.arguments[1], CommandLine.arguments[2])
guard let text = ProcessInfo.processInfo.environment["SPARKLE_ED_PRIVATE_KEY"],
      let seed = Data(base64Encoded: text.trimmingCharacters(in: .whitespacesAndNewlines)),
      let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: seed) else { fail("Falta la clave privada o no es válida") }
guard let info = NSDictionary(contentsOfFile: app + "/Contents/Info.plist"), let shipped = info["SUPublicEDKey"] as? String else { fail("La app no lleva SUPublicEDKey") }
guard Data(base64Encoded: shipped) == key.publicKey.rawRepresentation else { fail("La clave privada no es pareja de la que lleva la app") }
guard let data = FileManager.default.contents(atPath: dmg), let signature = try? key.signature(for: data) else { fail("No se pudo firmar \(dmg)") }
print(signature.base64EncodedString())
