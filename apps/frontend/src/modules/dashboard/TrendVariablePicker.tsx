import { useId } from 'react';
import type { TrendVariable, TrendVariableId } from '../../contracts/dashboard';
import styles from './dashboard.module.css';

interface TrendVariablePickerProps {
  variables: TrendVariable[];
  value: TrendVariableId;
  onChange: (id: TrendVariableId) => void;
}

/** Row of radio buttons choosing which variable the trend chart shows */
export function TrendVariablePicker({ variables, value, onChange }: TrendVariablePickerProps) {
  const name = useId();

  return (
    // Sin rótulo visible (02/12/2026): las tarjetas suben; el nombre queda para lectores de pantalla.
    // Un <legend> oculto con position:absolute dejaba el fieldset con alto 0 en Chrome.
    <fieldset className={styles.variablePicker} aria-label="Variable">
      <div className={styles.variableOptions}>
        {variables.map((v) => (
          <label key={v.id} className={styles.variableOption}>
            <input
              type="radio"
              name={name}
              value={v.id}
              checked={value === v.id}
              onChange={() => onChange(v.id)}
            />
            <span>
              {v.label}
              {v.unit && <span className={styles.variableUnit}> ({v.unit})</span>}
            </span>
          </label>
        ))}
      </div>
    </fieldset>
  );
}
