#include <fstream>
#include <sstream>
#include <iostream>
#include <iomanip>
#include <cassert>
int main() {
  std::ostringstream out;
  assert(out.precision() == 6);
  double a = 1.234567891e-7;
  double b = 1.0 - 6.172839456e-8;
  out << a << " " << b;
  std::cout << "default ostream precision: " << out.precision() << "\n";
  std::cout << "CODA-style stream: " << out.str() << "\n";
  std::cout << std::setprecision(17) << "full precision: " << a << " " << b << "\n";
  assert(out.str() == "1.23457e-07 1");
}
