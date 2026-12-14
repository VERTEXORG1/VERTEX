import pandas as pd, glob, sys, os
SC = os.environ.get('VX_SC')
def rd(n):
    return pd.read_csv(f'{SC}/reg/{n}.psv', sep='|', na_values=['NULL'], low_memory=False, encoding='cp850')
def crudo():
    fs = sorted(glob.glob(f'{SC}/crudo/crudo_*.psv'))
    df = pd.concat([pd.read_csv(f, sep='|', na_values=['NULL'], low_memory=False, dtype={'sonda_rom':str}) for f in fs], ignore_index=True)
    df['instante'] = pd.to_datetime(df['instante'])
    return df
def mapa_toma():
    m = rd('MapaToma'); m['toma_num'] = m.codigo.str.replace('toma_num=','').astype(int)
    return dict(zip(m.toma_num, m.num_nuevo))
