import unittest

from lower_jsx import LoweringError, lower


class LowerJsxTest(unittest.TestCase):
    def test_plain_jac_is_unchanged(self):
        source = r'''# jsx! <Unknown />
#* jsx! <Unknown />
  still a comment *#
def compare(jsx: int, n: int) -> bool { return jsx < n; }
glob text1 = """jsx! <Unknown />""";
glob text2 = f"{dict_value["jsx! <Unknown />"]}";
glob text3 = r"\";
'''
        self.assertEqual(lower(source), source)

    def test_nested_factories_keep_expression_order_and_lines(self):
        source = '''return jsx! <Counter>
    <Label caption={f"{captions()["}"]}"} changed={first() > 0} />
    <Button key={key(#* } *# 1)} caption={captions()["]"]} handler={handler} />
</Counter>;
'''
        self.assertEqual(
            lower(source),
            'return counter_desc(label_desc((f"{captions()["}"]}"), (first() > 0)), '
            'button_desc((key(#* } *# 1)), (captions()["]"]), (handler)))\n\n\n;\n',
        )

    def test_bad_markup_reports_source_location(self):
        for element, message in [
            ("<Image />", "unsupported JSX tag"),
            ("<Label changed={True} />", "expected attribute 'caption'"),
            ('<Label caption="hi" changed={True} />', "expected '{'"),
            ('<Label caption={} changed={True} />', "empty attribute expression"),
            ('<Label caption={f(]} changed={True} />', "mismatched delimiter"),
            ('<Label caption={a, b} changed={True} />', "expected one Jac expression"),
            ('<Label caption={a} changed={b} extra={c} />', "expected '/>'"),
            ('<Counter><Button /></Counter>', "expected <Label> child"),
            ('<Counter><Label caption={a} changed={b} />'
             '<Button key={a} caption={b} handler={c} /></Other>', "expected '</Counter>'"),
            ('<Lifecycle rows={rows}><LifecycleRow key={key} caption={key} '
             'changed={False} handler={action} /></Lifecycle>', "expected <LifecycleControl> child"),
        ]:
            with self.subTest(element=element):
                with self.assertRaises(LoweringError) as err:
                    lower("\nreturn jsx! " + element, "test.jac.jsx")
                self.assertRegex(str(err.exception), r"^test\.jac\.jsx:2:\d+: ")
                self.assertIn(message, str(err.exception))

    def test_lifecycle_schema_lowers_dynamic_rows_and_control(self):
        source = '''row = jsx! <LifecycleRow key={key} caption={title} changed={False} handler={hit} />;
return jsx! <Lifecycle rows={[row]}>
    <LifecycleControl caption={caption} changed={revision % 2 == 1} handler={advance} />
</Lifecycle>;
'''
        self.assertEqual(
            lower(source),
            'row = row_desc((key), (title), (False), (hit));\n'
            'return lifecycle_desc(([row]), control_desc((caption), (revision % 2 == 1), (advance)))\n\n;\n',
        )


if __name__ == "__main__":
    unittest.main()
