// localStorage throws in a sandboxed iframe and when it is full.
export const readStored = (key: string) => {
  try {
    return localStorage.getItem(key);
  } catch {
    return null;
  }
};

export const writeStored = (key: string, value: string) => {
  try {
    localStorage.setItem(key, value);
    return true;
  } catch {
    return false;
  }
};

export const removeStored = (key: string) => {
  try {
    localStorage.removeItem(key);
  } catch {
    return;
  }
};
