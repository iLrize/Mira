import Foundation
import MiraDomain
import Security

/// Porte 敏感字段 RSA 加密器（`RSA/None/PKCS1Padding` + Base64；CN 1024-bit / OS 2048-bit）。
public enum RSACipher {
    public static let cnPublicKeyBase64 =
        "MIGfMA0GCSqGSIb3DQEBAQUAA4GNADCBiQKBgQDDvekdPMHN3AYhm/vktJT+YJr7"
        + "cI5DcsNKqdsx5DZX0gDuWFuIjzdwButrIYPNmRJ1G8ybDIF7oDW2eEpm5sMbL9zs"
        + "9ExXCdvqrn51qELbqj0XxtMTIpaCHFSI50PfPpTFV9Xt/hmyVwokoOXFlAEgCn+Q"
        + "CgGs52bFoYMtyi+xEQIDAQAB"

    public static let osPublicKeyBase64 =
        "MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEA4PMS2JVMwBsOIrYWRluY"
        + "wEiFZL7Aphtm9z5Eu/anzJ09nB00uhW+ScrDWFECPwpQto/GlOJYCUwVM/raQpAj"
        + "/xvcjK5tNVzzK94mhk+j9RiQ+aWHaTXmOgurhxSp3YbwlRDvOgcq5yPiTz0+kSeK"
        + "ZJcGeJ95bvJ+hJ/UMP0Zx2qB5PElZmiKvfiNqVUk8A8oxLJdBB5eCpqWV6CUqDKQ"
        + "KSQP4sM0mZvQ1Sr4UcACVcYgYnCbTZMWhJTWkrNXqI8TMomekgny3y+d6NX/cFa6"
        + "6jozFIF4HCX5aW8bp8C8vq2tFvFbleQ/Q3CU56EWWKMrOcpmFtRmC18s9biZBVR/"
        + "8QIDAQAB"

    public static func encrypt(_ plaintext: String, region: AccountRegion) throws -> String {
        let spkiBase64 = region == .cn ? cnPublicKeyBase64 : osPublicKeyBase64
        guard let spkiData = Data(base64Encoded: spkiBase64) else {
            throw MiraError.storageUnavailable(detail: "Invalid embedded RSA public key")
        }
        // SecKeyCreateWithData 在 Apple 平台原生接受 PKCS#1 与 X.509 SPKI DER；
        // 剥离 SPKI 头后传入 PKCS#1 RSAPublicKey DER 可同时兼容全部 macOS/iOS 版本。
        let keyData = stripSPKIHeader(from: spkiData) ?? spkiData
        let attributes: [String: Any] = [
            kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
            kSecAttrKeyClass as String: kSecAttrKeyClassPublic,
        ]
        var createError: Unmanaged<CFError>?
        guard let secKey = SecKeyCreateWithData(keyData as CFData, attributes as CFDictionary, &createError) else {
            let reason = createError?.takeRetainedValue().localizedDescription ?? "Unknown SecKey error"
            throw MiraError.storageUnavailable(detail: "Failed to create RSA SecKey: \(reason)")
        }

        var encryptError: Unmanaged<CFError>?
        guard
            let encrypted = SecKeyCreateEncryptedData(
                secKey,
                .rsaEncryptionPKCS1,
                Data(plaintext.utf8) as CFData,
                &encryptError
            ) as Data?
        else {
            let reason = encryptError?.takeRetainedValue().localizedDescription ?? "Unknown encryption error"
            throw MiraError.storageUnavailable(detail: "RSA encryption failed: \(reason)")
        }
        return encrypted.base64EncodedString()
    }

    /// 定位 X.509 SPKI 中 BIT STRING（0x03）包裹的内层 PKCS#1 RSAPublicKey SEQUENCE（0x30）。
    private static func stripSPKIHeader(from spki: Data) -> Data? {
        let bytes = [UInt8](spki)
        // RSA OID: 1.2.840.113549.1.1.1 (06 09 2A 86 48 86 F7 0D 01 01 01)
        let rsaOID: [UInt8] = [0x06, 0x09, 0x2A, 0x86, 0x48, 0x86, 0xF7, 0x0D, 0x01, 0x01, 0x01]
        guard let oidRange = bytes.firstRange(of: rsaOID) else {
            return nil
        }
        var cursor = oidRange.upperBound
        // 跳过可选 NULL 参数（05 00）并找到 BIT STRING 标记（03）。
        while cursor < bytes.count && bytes[cursor] != 0x03 {
            cursor += 1
        }
        guard cursor + 2 < bytes.count, bytes[cursor] == 0x03 else {
            return nil
        }
        cursor += 1
        // 跳过 ASN.1 长度字节（短格式或长格式）。
        let lenByte = bytes[cursor]
        if lenByte & 0x80 == 0 {
            cursor += 1
        } else {
            let lenBytesCount = Int(lenByte & 0x7F)
            cursor += 1 + lenBytesCount
        }
        // 跳过 BIT STRING 首位未用比特计数（0x00）。
        guard cursor < bytes.count, bytes[cursor] == 0x00 else {
            return nil
        }
        cursor += 1
        guard cursor < bytes.count, bytes[cursor] == 0x30 else {
            return nil
        }
        return Data(bytes[cursor...])
    }
}
