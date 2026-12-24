# Encryption

How our projects encrypt data: the algorithms and parameters to use, and why. Last reviewed 2026-12-24.

## Purpose and scope

This is our reference for encrypting data in our projects. It fixes the **algorithms and parameters**. Each project chooses its own libraries, file format and key storage. [`reference/`](reference/) will hold a reference implementation in Go, Python and browser TypeScript, with a shared store format that projects may adopt ([#16](https://github.com/theanswer42/toolshed/issues/16)).

It covers one scenario: data encrypted to a public key, read back by unlocking a password-protected private key. It currently applies to [bt (bt-go)](https://github.com/theanswer42/bt-go) backups and [pergamon](https://github.com/theanswer42/pergamon)'s catalog and music files. When a different scenario comes up (say, transport security or signing releases), add it as a new section rather than stretching this one.

We compose standard building blocks through well-reviewed libraries. We never implement a primitive ourselves, and we never invent a construction where a standard one exists.

## Our scenario

One owner stores encrypted data on storage we don't trust. Anything that writes data needs only the public key. Reading data needs the owner's password.

**Parties**

- **Writer:** the bt backup run and pergamon's ingest app (later, perhaps the browser saving playlists). It holds only the public key, so it can run unattended and leaking it reveals nothing.
- **Storage:** S3, a local filesystem vault, the pergamon server. It sees only ciphertext plus the password-wrapped private key. We don't trust it for confidentiality or integrity.
- **Reader:** bt restore, and pergamon's web client in Firefox. It asks for the password, unlocks the private key in memory, and decrypts.

**Three operations**

1. **Set up keys (once).** Generate a key pair. Derive a key-encryption key from the password, and use it to encrypt (wrap) the private key. Store the public key and the wrapped private key; both may sit next to the data.
2. **Encrypt an object (every write).** Generate a fresh random data key. Encrypt the object with it. Use the public key to wrap the data key. Store the wrapped data key in the object's header, ahead of the ciphertext.
3. **Decrypt an object.** Password, then key-encryption key, then private key, then the object's data key, then the plaintext, verifying integrity at every step.

```mermaid
flowchart TD
    P["Password (typed by owner)"] -->|Argon2id| K["Key-encryption key"]
    K -->|AES-256-GCM unwraps| SK["Private key (stored wrapped)"]
    SK -->|"X-Wing decapsulates (HPKE)"| DK["Data key (one per object)"]
    DK -->|"AES-256-GCM, 64 KiB chunks"| O["Object plaintext"]
    SK -. key pair .- PK["Public key (not secret)"]
    PK -->|the only key writers hold| W["Writer (backup run, ingest):<br/>new random data key per object,<br/>wraps it to the public key (X-Wing),<br/>encrypts chunks with AES-256-GCM"]
```

Reading walks the chain from the password down. Writing never touches it; the writer needs only the public key.

**Threat model**

- In scope: someone who copies everything in storage, including the wrapped private key. For the private key, the password and the cost of guessing it are then the only barrier.
- In scope: "harvest now, decrypt later". Ciphertext copied today is kept until a quantum computer can break it. Backups and a private catalog are exactly the long-lived data this targets.
- In scope: detecting corruption or modification of any stored object.
- Handled outside cryptography: an attacker who *writes* objects. The public key isn't secret, so anyone holding it can create a valid-looking object. We rely on storage write access control rather than signatures (decided 2026-12-07).
- **Hard requirement on infrastructure:** tight read and write access control on all storage. If any step later fails (a guessed password, a broken algorithm), encryption can't protect copies already taken, so preventing copies is the first line of defence.
- Out of scope: a compromised device while it holds the unlocked key; metadata such as object count, sizes and timing; deletion and availability.

**What every design must guarantee**

- Confidentiality that holds for decades, including against a future quantum computer.
- Tampering is detected before any plaintext is used.
- Writers never need a secret.
- The password is the single root. Changing it re-wraps only the private key, not the data.
- Every stored object records which algorithm suite produced it, so we can change suites later without guessing.

## Kinds of algorithms

Our scenario uses six kinds of algorithm. A quantum computer **breaks** the public-key kinds outright (Shor's algorithm). It only **weakens** the symmetric and hash kinds, roughly halving their strength (Grover's algorithm), and 256-bit keys absorb that.

| Kind | What it does | Where we use it | Common choices | Quantum effect |
| --- | --- | --- | --- | --- |
| Password KDF (password hashing) | Turns a human password into a key. It is deliberately slow and memory-hungry, so each guess is expensive. | Unlocking the private key | Argon2id, scrypt, PBKDF2 | Minor. Guessing gets at most a square-root speedup, which is hard to use against memory-hard functions. Password strength is the real limit. |
| AEAD (authenticated encryption) | Encrypts and adds a tag that detects any change. It can also protect unencrypted header bytes ("associated data"). | Encrypting objects, wrapping the private key, wrapping data keys | AES-256-GCM, ChaCha20-Poly1305, XChaCha20-Poly1305 | Weakened only. A 256-bit key keeps about 128-bit strength. |
| KEM (key encapsulation) | Lets anyone with the public key create a secret that only the private key can recover. It is the modern form of public-key encryption. | Wrapping each object's data key | Classical: X25519, ECDH P-256/P-384, RSA. Post-quantum: ML-KEM. Hybrid: X-Wing | **Broken** for all classical choices. This is the step that must change. |
| KDF (key derivation) | Turns a high-entropy secret into keys of the right size, with a label per purpose so keys never get reused across jobs. | After the KEM; deriving subkeys | HKDF-SHA-256, HKDF-SHA-384/512, SHA-3/SHAKE | Weakened only; fine at these sizes. |
| Hash | A fixed-size fingerprint of data. | bt's content addressing (dedup), and inside KDFs | SHA-256, SHA-384/512, SHA-3, BLAKE3 | Weakened only; SHA-256 keeps a large margin. |
| Signature (or MAC) | Proves who produced the data. Signatures use a key pair; MACs use a shared secret. | Not used (see Decisions) | Classical: Ed25519, ECDSA. Post-quantum: ML-DSA, SLH-DSA. MAC: HMAC | **Broken** for classical signatures; MACs are fine. |

KEM, KDF and AEAD are usually packaged together as one standard "encrypt to a public key" scheme called [HPKE (RFC 9180)](https://www.rfc-editor.org/rfc/rfc9180). age is built the same way. Using a standard bundle is safer than wiring the three together ourselves, because the subtle parts (binding the keys and context into the derivation) are already done.

Encrypting the private key under the password is the same pattern with a password KDF in place of the KEM: password KDF, then AEAD.

## Baseline until recently (before post-quantum)

Until the post-quantum push, the standard answer for our scenario was X25519 for the public-key step, with a modern AEAD and Argon2id around it. That is essentially what age and bt-go use today.

| Step | Typical choice | Why it was the default |
| --- | --- | --- |
| Password KDF | Argon2id ([RFC 9106](https://www.rfc-editor.org/rfc/rfc9106)), or scrypt (age's passphrase mode uses scrypt) | Memory-hard, so GPU and ASIC guessing gets expensive |
| Private-key wrap | ChaCha20-Poly1305 or AES-256-GCM | Fast, standard, authenticated |
| KEM | X25519 (DHKEM(X25519) in HPKE, or age's X25519 recipients) | Small 32-byte keys, fast, hard to misuse |
| KDF | HKDF-SHA-256 | The default in HPKE, TLS 1.3 and age |
| Object encryption | ChaCha20-Poly1305 or AES-256-GCM, split into chunks of about 64 KiB for large files (as age's STREAM construction does) | Lets large files stream, and limits damage from a bad chunk |
| Hash | SHA-256 (or BLAKE3) | Universal and fast |

Two packaged forms of this were common, and either was a fine answer:

- **age** with X25519 recipients and a passphrase-encrypted identity file.
- **HPKE** with suite `DHKEM(X25519, HKDF-SHA256) / HKDF-SHA256 / ChaCha20Poly1305`, plus a project-defined file layout.

Everything in this baseline except X25519 survives the quantum transition. The symmetric and hash parts need at most a size check.

## What changes with post-quantum

Only the KEM step must change: X25519 gets replaced by, or combined with, ML-KEM. The rest of the baseline stays, with 256-bit symmetric keys throughout. We should change now, before bt or pergamon store real data, because anything encrypted with X25519 alone can be harvested today and decrypted later.

**What the sources say**

- The [NSA advisory (Dec 2026)](https://media.defense.gov/2026/Dec/01/2004039413/-1/-1/0/CSA_Immediate_Actions_Push_Toward_PQC.PDF) is mostly about networks and PKI: TLS, certificates and firmware. Two parts apply to us. It says to flag data needing long-term protection first. Its appendix lists the CNSA 2.0 suite: AES-256, ML-KEM-1024, ML-DSA-87, and SHA-384 or SHA-512. CNSA 2.0 binds US national security systems, not us; we use it as a reference point.
- [NIST IR 8547](https://csrc.nist.gov/pubs/ir/8547/final) (final, Oct 2026) deprecates every quantum-vulnerable key-establishment and signature algorithm after 2030 and disallows them after 2035. That includes X25519, P-256 and P-384 used on their own.
- The advisory doesn't cover password KDFs. Argon2id is unaffected in practice.

**Pure or hybrid: the one real choice**

A *pure* design uses ML-KEM alone. A *hybrid* runs X25519 and ML-KEM side by side and combines both secrets, so an attacker must break both. The case for a hybrid is about ML-KEM's newness, not about quantum computers. ML-KEM was standardized in 2024. If a classical attack on it appears, or (more likely) an implementation bug, the X25519 half still protects the data. The case against is a little more size and complexity, and stricter policies such as CNSA 2.0 that want the approved algorithm alone.

| Option | KEM | Who uses it | For | Against |
| --- | --- | --- | --- | --- |
| A. Hybrid, ML-KEM-768 (chosen) | MLKEM768-X25519, also called [X-Wing](https://datatracker.ietf.org/doc/draft-connolly-cfrg-xwing-kem/) | age v1.3+, Go's `crypto/hpke`, the planned WebCrypto default, TLS in all major browsers | Safe if *either* half holds. The most widely implemented choice. NIST names ML-KEM-768 its default. | Not CNSA 2.0 (ML-KEM-768 rather than 1024, and X25519 isn't a CNSA curve) |
| B. Hybrid, ML-KEM-1024 | MLKEM1024-P384 | Go's `crypto/hpke`, the HPKE post-quantum draft | Safe if either half holds, and both halves are CNSA-listed algorithms | Fewer implementations, especially in JavaScript. Bigger keys and ciphertexts. |
| C. Pure, CNSA 2.0 | ML-KEM-1024 | NSA guidance for national security systems | Simplest. Matches the advisory exactly. | No fallback if ML-KEM or its implementation fails |

Size doesn't separate them for us. Even option B adds only about 1.6 KB per object and 1.6 KB of public key, which is noise next to music files and backup blobs.

**Decision: option A (hybrid).** It protects against both a quantum computer and an ML-KEM surprise, and it has the best library support in both Go and the browser. ML-KEM-768's strength is roughly that of AES-192, a large margin for our data. Option B is the upgrade path if we ever want CNSA-listed algorithms throughout. The suite identifier in every object (see the spec) makes that switch cheap.

## The spec: suite `pq1`

Use suite `pq1` for all new encrypted data. It uses Argon2id to protect the private key. Each object gets a fresh data key and is encrypted with AES-256-GCM, and the data key is wrapped with HPKE using X-Wing (MLKEM768-X25519).

| Step | Algorithm | Required parameters |
| --- | --- | --- |
| Key pair | MLKEM768-X25519 (X-Wing) | Generate from the OS random source. Store the private key in its 32-byte seed form. |
| Password KDF | Argon2id ([RFC 9106](https://www.rfc-editor.org/rfc/rfc9106)) | Memory ≥ 64 MiB, passes ≥ 3, lanes = 4 (RFC 9106's low-memory setting), 16-byte random salt, 32-byte output. Store the parameters and salt with the wrapped key. |
| Private-key wrap | AES-256-GCM | Random 12-byte nonce. Associated data = suite id + KDF parameters + salt + public key. |
| Data key | 32 random bytes | A new one for every object. Never reused. |
| Data-key wrap | HPKE base mode, suite MLKEM768-X25519 / HKDF-SHA256 / AES-256-GCM | `info` = a fixed context string per project and purpose (for example `bt/v1/object`). Associated data = the object header's fixed fields. |
| Object encryption | AES-256-GCM in 64 KiB chunks | Per-object key derived with HKDF-SHA-256 from the data key, a 16-byte random header nonce, and a hash of the header. Chunk nonce = 11-byte counter + 1-byte "last chunk" flag (as in age's STREAM). |
| Content hash | SHA-256 | Fine for integrity and dedup, but never visible to storage (rule 8) |

**Rules**

1. **Label everything.** Every stored object and key file starts with its suite id. Readers reject unknown ids and never fall back to a weaker suite.
2. **Authenticate the whole object.** The header is bound into the payload key, and the last-chunk flag detects truncation. No chunk's plaintext is used before its tag verifies.
3. **Randomness comes from the OS only:** Go's `crypto/rand`, Python's `secrets` (or `os.urandom`), the browser's `crypto.getRandomValues`.
4. **Unlocked keys stay in memory.** The private key and data keys are never written to disk unwrapped; clear them when done where the language allows.
5. **Password change** re-wraps the private key; data is untouched. **Key rotation** means a new key pair for new objects, keeping old private keys (wrapped) to read old data.
6. **Use library implementations** of HPKE (RFC 9180 plus the post-quantum draft), Argon2id and AES-GCM. Never hand-write ML-KEM, the hybrid combiner or GCM.
7. **Test against published vectors**, and if two codebases share a format, test that each reads what the other writes.
8. **Never name stored objects by their plaintext checksum.** A raw content hash visible to storage tells anyone holding a copy of a known file that you have it too. Use identifiers that reveal nothing about the content (random IDs, say). Plaintext hashes may live only in encrypted or local metadata. Each project decides how.

**Strict variant (`pq1-cnsa`)**, if we switch to option B: MLKEM1024-P384 / HKDF-SHA384 / AES-256-GCM for the KEM, HKDF-SHA-384 for payload keys, and SHA-384 for hashes. Everything else stays the same.

**Library support (checked Dec 2026)**

- **Go:** `crypto/hpke` (Go 1.26+) [provides](https://pkg.go.dev/crypto/hpke) MLKEM768X25519, MLKEM1024-P384, HKDF-SHA256 and AES-256-GCM. Argon2id is in `golang.org/x/crypto/argon2`. age v1.3+ uses the same X-Wing KEM for its post-quantum keys.
- **Firefox:** native WebCrypto has AES-GCM and X25519. ML-KEM is in [Firefox 157](https://developer.mozilla.org/en-US/Firefox/Releases/157) but off by default, and Argon2 isn't shipped yet. For now pergamon's client needs a JavaScript or WASM library for ML-KEM/HPKE and Argon2id, with AES-GCM done natively. The [WebCrypto modern-algorithms draft](https://wicg.github.io/webcrypto-modern-algos) should make the library unnecessary later.

## Decisions and open items

**Decisions**

| Date | Decision | Reason |
| --- | --- | --- |
| 2026-12-07 | Hybrid KEM: option A, X-Wing (MLKEM768-X25519) | Safe if either half holds; best library support in Go and the browser |
| 2026-12-07 | No signatures on objects | Storage access control keeps out unauthorized writers, and signing keys would need ongoing maintenance. Revisit if we take that on. |
| 2026-12-07 | Objects are never stored under their plaintext checksum (rule 8) | A visible content hash reveals which known files are stored. Each project decides how; bt will likely use content UUIDs. |
| 2026-12-07 | Password custody is out of scope | The password lives in a password manager or on paper, a human process outside this spec |

**Open items**

- **Reference implementation.** A local file-encryption tool in Go, Python and browser TypeScript, all working on one shared store format. Tracked in [#16](https://github.com/theanswer42/toolshed/issues/16) to [#20](https://github.com/theanswer42/toolshed/issues/20).
- **Argon2id cost on the phone.** Check unlock time for 64 MiB / 3 passes in Firefox on Android, and raise the parameters on devices that can afford it. Measured in the browser implementation ([#20](https://github.com/theanswer42/toolshed/issues/20)).

**Out of scope**

- A mandatory file and header layout. The reference implementation defines a shared reference format ([#16](https://github.com/theanswer42/toolshed/issues/16)); bt and pergamon may adopt it or define their own, carrying the fields the spec requires (suite id, KEM ciphertext, wrapped data key, nonces).
- Transport security (TLS to S3 and the auth gateway), which the infrastructure handles.
- Signing code or releases, multiple users, and sharing with other people. Each is a new scenario if it comes up.

## Sources

- [NSA, Immediate Actions to Push Toward Post-Quantum (Dec 2026)](https://media.defense.gov/2026/Dec/01/2004039413/-1/-1/0/CSA_Immediate_Actions_Push_Toward_PQC.PDF)
- [NIST IR 8547, Transition to Post-Quantum Cryptography Standards (Oct 2026)](https://csrc.nist.gov/pubs/ir/8547/final)
- [RFC 9180, HPKE](https://www.rfc-editor.org/rfc/rfc9180)
- [draft-ietf-hpke-pq, post-quantum and hybrid KEMs for HPKE](https://datatracker.ietf.org/doc/draft-ietf-hpke-pq/)
- [X-Wing hybrid KEM draft](https://datatracker.ietf.org/doc/draft-connolly-cfrg-xwing-kem/)
- [RFC 9106, Argon2](https://www.rfc-editor.org/rfc/rfc9106)
- [OWASP Password Storage Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Password_Storage_Cheat_Sheet.html) (login-server minimums; ours are higher because we unlock rarely)
- [Go crypto/hpke](https://pkg.go.dev/crypto/hpke)
- [age](https://github.com/FiloSottile/age), post-quantum keys from v1.3.0
- [Firefox 157 developer release notes](https://developer.mozilla.org/en-US/Firefox/Releases/157)
- [Modern Algorithms in the Web Cryptography API (draft)](https://wicg.github.io/webcrypto-modern-algos)
