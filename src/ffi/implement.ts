import upng from "upng-js";

export async function doDecodeDataFromImage(imageUrl: string) {
  const response = await fetch(imageUrl);
  if (!response.ok) {
    throw new Error(`HTTP ${response.status}: ${imageUrl}`);
  }
  const buffer = await response.arrayBuffer();
  const img = upng.decode(buffer);
  const rgba = upng.toRGBA8(img)[0];
  if (!rgba) throw new Error("图片解码失败");
  const data = new Uint8Array(rgba);

  // 每个像素的四个通道各存半个字节（低 4 位），按 R G B A 的顺序拼回去。
  // 只在需要时取，不按整张图开数组。
  const nibbleAt = (index: number) =>
    data[(index >> 2) * 4 + (index & 3)]! & 0x0f;
  const byteAt = (index: number) =>
    nibbleAt(index * 2) | (nibbleAt(index * 2 + 1) << 4);

  if (data.length < 16) throw new Error("数据长度不足");

  const availableBytes = data.length >> 1;
  const dataLen =
    (byteAt(0) | (byteAt(1) << 8) | (byteAt(2) << 16) | (byteAt(3) << 24)) >>>
    0;

  if (dataLen <= 0 || dataLen > availableBytes - 4) {
    throw new Error(
      `数据长度不合法：声明 ${dataLen}，实际可用 ${availableBytes - 4}`,
    );
  }

  const resultBytes = new Uint8Array(dataLen);
  for (let i = 0; i < dataLen; i++) {
    resultBytes[i] = byteAt(4 + i);
  }
  return resultBytes;
}

export const doDecryptData = async (
  encryptedData: Uint8Array,
  password: string,
): Promise<string> => {
  const { salt, iv, ciphertext } = extractEncryptionComponents(encryptedData);
  const derivedKey = await deriveKeyFromPassword(password, salt);
  const plaintext = await decryptWithAesGcm(derivedKey, iv, ciphertext);
  if (!plaintext) {
    throw new Error("unable to decrypt data");
  }
  return new TextDecoder().decode(plaintext);
};

export const doRenderRawHTML = (contentStr: string) => {
  // inject hash listener before </head>
  const setupHashReload = () => {
    window.addEventListener("hashchange", () => {
      location.reload();
    });
  };
  const refreshScript = `<script>(${setupHashReload.toString()})();</script>`;

  if (contentStr.includes("</head>")) {
    contentStr = contentStr.replace("</head>", refreshScript + "\n</head>");
  } else {
    contentStr += refreshScript;
  }

  // 等当前这一帧的 DOM 补丁跑完再整份替换，避免和渲染时序抢。
  setTimeout(() => {
    document.open();
    (document as any).write(contentStr);
    document.close();
  }, 0);
};

export const doDownloadFile = async (
  url: string,
  onProgress: (percent: number) => void,
): Promise<Uint8Array> => {
  const response = await fetch(url);

  if (!response.ok) {
    throw new Error(`HTTP error! status: ${response.status}`);
  }

  const lengthStr = response.headers.get("Content-Length");
  if (!lengthStr) throw new Error("unable to get file size");
  const length = parseInt(lengthStr, 10);

  const reader = response.body!.getReader();
  const chunks: Uint8Array[] = [];
  let loaded = 0;

  while (true) {
    const { done, value } = await reader.read();
    if (done) break;
    chunks.push(value);
    loaded += value.length;
    const percent = parseFloat(((loaded / length) * 100).toFixed(1));
    onProgress(percent);
  }

  const allChunks = new Uint8Array(loaded);
  let position = 0;
  for (const chunk of chunks) {
    allChunks.set(chunk, position);
    position += chunk.length;
  }
  return allChunks;
};
// not export --------------------------------------------------------------------

const extractEncryptionComponents = (encryptedData: Uint8Array) => {
  const salt = encryptedData.slice(0, 16);
  const iv = encryptedData.slice(16, 32);
  const ciphertext = encryptedData.slice(32);
  return { salt, iv, ciphertext };
};

const deriveKeyFromPassword = async (
  password: string,
  salt: Uint8Array,
): Promise<CryptoKey> => {
  const pwBytes = new TextEncoder().encode(password);
  const keyMaterial = await crypto.subtle.importKey(
    "raw",
    pwBytes,
    "PBKDF2",
    false,
    ["deriveKey"],
  );
  const derivedKey = await crypto.subtle.deriveKey(
    {
      name: "PBKDF2",
      salt: salt as BufferSource,
      iterations: 10000,
      hash: "SHA-256",
    },
    keyMaterial,
    {
      name: "AES-GCM",
      length: 256,
    },
    false,
    ["decrypt"],
  );
  return derivedKey;
};

const decryptWithAesGcm = async (
  key: CryptoKey,
  iv: Uint8Array,
  ciphertext: Uint8Array,
): Promise<Uint8Array | null> => {
  // 解密
  const decrypted = await crypto.subtle.decrypt(
    {
      name: "AES-GCM",
      iv: iv as BufferSource,
    },
    key,
    ciphertext as BufferSource,
  );
  return new Uint8Array(decrypted);
};
